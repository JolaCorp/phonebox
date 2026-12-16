using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography.X509Certificates;
using Microsoft.AspNetCore.Hosting.Server;
using Microsoft.AspNetCore.Hosting.Server.Features;
using Microsoft.AspNetCore.Server.Kestrel.Core;

namespace PhoneBox.Agent;

/// <summary>Snapshot of the dynamic LAN/VPN HTTPS listener reported by <c>GET /api/lan</c>.</summary>
internal sealed record LanListenerStatus(
    bool Active,
    IReadOnlyList<string> BoundHosts,
    string? PortProblem);

/// <summary>
/// In-memory <see cref="IConfigurationProvider"/> feeding Kestrel's <c>Endpoints</c> section so Kestrel can
/// add and remove individual per-IP HTTPS listeners on the fly via <c>Configure(config, reloadOnChange: true)</c>
/// without touching the loopback HTTP listener (<c>127.0.0.1:8765</c>) or unchanged LAN/VPN interfaces.
/// </summary>
internal sealed class DynamicKestrelConfigProvider : ConfigurationProvider, IConfigurationSource
{
    private readonly Lock _lock = new();

    public IConfigurationProvider Build(IConfigurationBuilder builder) => this;

    /// <summary>Replaces the configured Kestrel endpoints and notifies Kestrel only if the map actually changed.</summary>
    public bool SetEndpoints(IReadOnlyDictionary<string, string> endpointsByName)
    {
        lock (_lock)
        {
            var next = new Dictionary<string, string?>(StringComparer.OrdinalIgnoreCase);
            foreach (var (name, url) in endpointsByName)
                next[$"Endpoints:{name}:Url"] = url;
            if (Data.Count == next.Count && next.All(kv => Data.TryGetValue(kv.Key, out var cur) && string.Equals(cur, kv.Value, StringComparison.Ordinal)))
                return false;
            Data = next;
            OnReload();
            return true;
        }
    }
}

/// <summary>
/// Dynamically binds and unbinds Kestrel HTTPS listeners for the exact Wi-Fi and VPN (Tailscale, Tacete,
/// WireGuard) IP addresses reported by <see cref="Lan.Addresses()"/> — never binding <c>0.0.0.0</c> or wired
/// Ethernet interfaces. Reacts to <see cref="NetworkChange"/> events and a lightweight fallback poll timer.
/// </summary>
internal sealed class LanListener : IDisposable
{
    internal static readonly TimeSpan DefaultPollInterval = TimeSpan.FromSeconds(12);
    internal static readonly TimeSpan DefaultDebounce = TimeSpan.FromMilliseconds(350);
    private static readonly TimeSpan DefaultReloadSettleTimeout = TimeSpan.FromSeconds(2);
    private static readonly IReadOnlyDictionary<string, string> EmptyEndpoints = new Dictionary<string, string>();
    private static readonly HashSet<string> EmptyHostSet = new(StringComparer.OrdinalIgnoreCase);

    private readonly int _lanPort;
    private readonly X509Certificate2 _cert;
    private readonly Func<IReadOnlyList<string>> _addressSource;
    private readonly Func<int, IPAddress, string?> _portProber;
    private readonly Action _invalidateMacWifi;
    private readonly TimeSpan _pollInterval;
    private readonly TimeSpan _debounce;
    private readonly TimeSpan _reloadSettleTimeout;
    private readonly bool _subscribeNetworkEvents;

    private readonly DynamicKestrelConfigProvider _configProvider = new();
    private readonly IConfigurationRoot _configuration;
    private readonly SemaphoreSlim _reconcileGate = new(1, 1);
    private readonly SemaphoreSlim _wakeSignal = new(0, 1);
    private readonly Lock _lifecycleLock = new();

    private IServer? _server;
    private ILogger? _logger;
    private CancellationTokenSource? _loopCts;
    private Task? _loopTask;
    private bool _subscribed;
    private volatile bool _started;
    private int _pendingNetworkChange;
    private bool _disposed;

    private HashSet<string> _configuredHosts = new(StringComparer.OrdinalIgnoreCase);
    private LanListenerStatus _status = new(false, [], null);

    public LanListener(
        int lanPort,
        X509Certificate2 cert,
        Func<IReadOnlyList<string>>? addressSource = null,
        Func<int, IPAddress, string?>? portProber = null,
        Action? invalidateMacWifi = null,
        TimeSpan? pollInterval = null,
        TimeSpan? debounce = null,
        TimeSpan? reloadSettleTimeout = null,
        bool subscribeNetworkEvents = true)
    {
        _lanPort = lanPort;
        _cert = cert;
        _addressSource = addressSource ?? Lan.Addresses;
        _portProber = portProber ?? ((port, ip) => Lan.PortProblem(port, ip));
        _invalidateMacWifi = invalidateMacWifi ?? Lan.InvalidateMacWifiCache;
        _pollInterval = pollInterval ?? DefaultPollInterval;
        _debounce = debounce ?? DefaultDebounce;
        _reloadSettleTimeout = reloadSettleTimeout ?? DefaultReloadSettleTimeout;
        _subscribeNetworkEvents = subscribeNetworkEvents;
        _configuration = new ConfigurationBuilder().Add(_configProvider).Build();
    }

    public int Port => _lanPort;
    public IConfiguration Configuration => _configuration;
    public bool IsActive => Status().Active;
    public LanListenerStatus Status() => Volatile.Read(ref _status);

    /// <summary>Raised whenever the set of bound LAN/VPN IP addresses changes.</summary>
    public event Action? EndpointsChanged;

    /// <summary>
    /// Computes the initial set of bindable Wi-Fi/VPN endpoints before Kestrel starts so an unavailable
    /// interface or port conflict never prevents the agent from starting its local settings server.
    /// </summary>
    public void Initialize()
    {
        var desiredHosts = NormalizeHosts(_addressSource());
        if (desiredHosts.Count == 0)
        {
            _configuredHosts = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            _configProvider.SetEndpoints(EmptyEndpoints);
            Volatile.Write(ref _status, new LanListenerStatus(false, [], "no-wifi"));
            return;
        }

        var bindable = new List<string>(desiredHosts.Count);
        string? problem = null;
        foreach (var host in desiredHosts)
        {
            var err = ProbeSafe(IPAddress.Parse(host));
            if (err is null) bindable.Add(host);
            else problem = MergeProblem(problem, err);
        }

        _configuredHosts = new HashSet<string>(bindable, StringComparer.OrdinalIgnoreCase);
        _configProvider.SetEndpoints(BuildEndpointMap(bindable, _lanPort));
        Volatile.Write(ref _status, new LanListenerStatus(bindable.Count > 0, bindable.ToArray(), problem));
    }

    /// <summary>Configures Kestrel to serve the agent's pinned TLS certificate on dynamically managed endpoints.</summary>
    public void ConfigureKestrel(KestrelServerOptions options)
    {
        options.ConfigureHttpsDefaults(https =>
        {
            https.ServerCertificate = _cert;
        });
        options.Configure(_configuration, reloadOnChange: true);
    }

    /// <summary>Registers this listener and its host lifecycle bridge with ASP.NET Core DI.</summary>
    public void Register(IServiceCollection services)
    {
        services.AddSingleton(this);
        services.AddHostedService(sp => new LanListenerHost(
            sp.GetRequiredService<LanListener>(),
            sp.GetRequiredService<IServer>(),
            sp.GetRequiredService<IHostApplicationLifetime>(),
            sp.GetRequiredService<ILogger<LanListener>>()));
    }

    internal void StartWatching(IServer server, ILogger logger)
    {
        lock (_lifecycleLock)
        {
            if (_disposed || _loopTask is not null) return;
            _server = server;
            _logger = logger;
            _started = true;

            // Sync initial status against what Kestrel actually bound on startup.
            var actual = ReadActualBoundHosts();
            var current = Status();
            var ordered = SortedHosts(actual, current.BoundHosts);
            var problem = current.PortProblem;
            if (_configuredHosts.Any(h => !actual.Contains(h)))
            {
                foreach (var missing in _configuredHosts.Where(h => !actual.Contains(h)))
                    problem = MergeProblem(problem, ProbeSafe(IPAddress.Parse(missing)) ?? "failed");
                _configuredHosts = new HashSet<string>(actual, StringComparer.OrdinalIgnoreCase);
                _configProvider.SetEndpoints(BuildEndpointMap(actual, _lanPort));
            }
            Volatile.Write(ref _status, new LanListenerStatus(actual.Count > 0, ordered, problem));

            if (_subscribeNetworkEvents && !_subscribed)
            {
                NetworkChange.NetworkAddressChanged += OnNetworkChanged;
                NetworkChange.NetworkAvailabilityChanged += OnNetworkChanged;
                _subscribed = true;
            }

            _loopCts = new CancellationTokenSource();
            _loopTask = Task.Run(() => RunLoopAsync(_loopCts.Token));
        }
    }

    internal async Task StopWatchingAsync()
    {
        Task? loop;
        CancellationTokenSource? cts;
        lock (_lifecycleLock)
        {
            UnsubscribeNetworkEventsLocked();
            _started = false;
            loop = _loopTask;
            cts = _loopCts;
            _loopTask = null;
            _loopCts = null;
        }

        if (cts is not null)
        {
            try { cts.Cancel(); } catch (ObjectDisposedException) { }
        }
        if (loop is not null)
        {
            try { await loop; }
            catch (OperationCanceledException) { }
        }
        cts?.Dispose();
    }

    /// <summary>Requests an asynchronous reconcile on the background loop.</summary>
    public void TriggerReconcile(bool invalidateMacWifi = false)
    {
        if (invalidateMacWifi) Interlocked.Exchange(ref _pendingNetworkChange, 1);
        TrySignalWake();
    }

    /// <summary>True when <paramref name="currentHosts"/> differs from what is currently bound and no port conflict is active.</summary>
    public bool NeedsImmediateReconcile(IReadOnlyCollection<string> currentHosts)
    {
        if (!_started) return false;
        var status = Status();
        if (status.PortProblem == "no-wifi") return currentHosts.Count > 0;
        if (status.PortProblem is not null) return false;
        if (currentHosts.Count == 0) return status.BoundHosts.Count > 0;
        return Lan.HasUnboundAddresses(status.BoundHosts, currentHosts)
            || status.BoundHosts.Count != currentHosts.Count;
    }

    /// <summary>
    /// Reconciles Kestrel's HTTPS endpoints against the current <see cref="Lan.Addresses()"/> set, keeping
    /// unchanged bound IPs untouched and handling port conflicts without crashing the agent.
    /// </summary>
    public async Task<LanListenerStatus> ReconcileAsync(bool invalidateMacWifi = false, CancellationToken ct = default)
    {
        await _reconcileGate.WaitAsync(ct);
        try
        {
            if (invalidateMacWifi)
                _invalidateMacWifi();

            var before = Status();
            var actualBound = _server is not null
                ? ReadActualBoundHosts()
                : new HashSet<string>(_configuredHosts, StringComparer.OrdinalIgnoreCase);
            var desiredHosts = NormalizeHosts(_addressSource());

            if (desiredHosts.Count == 0)
            {
                var changed = _configProvider.SetEndpoints(EmptyEndpoints);
                if (changed)
                {
                    actualBound = _server is not null
                        ? await WaitForBindingsAsync(EmptyHostSet, ct)
                        : new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                }
                _configuredHosts = new HashSet<string>(actualBound, StringComparer.OrdinalIgnoreCase);
                var noWifi = new LanListenerStatus(actualBound.Count > 0, SortedHosts(actualBound, desiredHosts), "no-wifi");
                PublishStatus(before, noWifi);
                return noWifi;
            }

            // Preserve already-bound hosts that are still desired without probing them (probing our own
            // listener would report in-use). Probe only newly added addresses.
            var candidateHosts = new List<string>(desiredHosts.Count);
            string? probeProblem = null;
            foreach (var host in desiredHosts)
            {
                if (actualBound.Contains(host))
                {
                    candidateHosts.Add(host);
                    continue;
                }
                var err = ProbeSafe(IPAddress.Parse(host));
                if (err is null) candidateHosts.Add(host);
                else probeProblem = MergeProblem(probeProblem, err);
            }

            var candidateSet = new HashSet<string>(candidateHosts, StringComparer.OrdinalIgnoreCase);
            var configChanged = _configProvider.SetEndpoints(BuildEndpointMap(candidateHosts, _lanPort));
            if (configChanged)
            {
                actualBound = _server is not null
                    ? await WaitForBindingsAsync(candidateSet, ct)
                    : new HashSet<string>(candidateSet, StringComparer.OrdinalIgnoreCase);
            }

            // Handle rare TOCTOU failures where Kestrel couldn't bind a candidate that probed free milliseconds earlier.
            var finalProblem = probeProblem;
            if (_server is not null)
            {
                var missing = candidateHosts.Where(h => !actualBound.Contains(h)).ToList();
                if (missing.Count > 0)
                {
                    var retryable = new List<string>();
                    foreach (var host in missing)
                    {
                        var err = ProbeSafe(IPAddress.Parse(host));
                        if (err is null) retryable.Add(host);
                        else finalProblem = MergeProblem(finalProblem, err);
                    }

                    // If Kestrel aborted a multi-endpoint reload on one bad host while another is still free,
                    // retry once with only the healthy hosts so good interfaces aren't left unbound.
                    if (retryable.Count > 0 && retryable.Count < missing.Count)
                    {
                        var healthy = actualBound.Concat(retryable).Distinct(StringComparer.OrdinalIgnoreCase).ToList();
                        var healthySet = new HashSet<string>(healthy, StringComparer.OrdinalIgnoreCase);
                        if (_configProvider.SetEndpoints(BuildEndpointMap(healthy, _lanPort)))
                            actualBound = await WaitForBindingsAsync(healthySet, ct);
                        foreach (var stillMissing in healthy.Where(h => !actualBound.Contains(h)))
                            finalProblem = MergeProblem(finalProblem, ProbeSafe(IPAddress.Parse(stillMissing)) ?? "failed");
                    }
                    else
                    {
                        foreach (var host in retryable)
                            finalProblem = MergeProblem(finalProblem, "failed");
                    }

                    // Align config to actual bound endpoints so failed hosts can be retried cleanly on the next reconcile.
                    _configProvider.SetEndpoints(BuildEndpointMap(actualBound, _lanPort));
                }
            }

            _configuredHosts = new HashSet<string>(actualBound, StringComparer.OrdinalIgnoreCase);
            var nextStatus = new LanListenerStatus(
                actualBound.Count > 0,
                SortedHosts(actualBound, desiredHosts),
                finalProblem);
            PublishStatus(before, nextStatus);
            return nextStatus;
        }
        finally
        {
            _reconcileGate.Release();
        }
    }

    private async Task RunLoopAsync(CancellationToken ct)
    {
        while (!ct.IsCancellationRequested)
        {
            bool signaled;
            try
            {
                signaled = await _wakeSignal.WaitAsync(_pollInterval, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                break;
            }
            catch (ObjectDisposedException)
            {
                break;
            }

            var fromNetworkEvent = Interlocked.Exchange(ref _pendingNetworkChange, 0) != 0;
            if (signaled && fromNetworkEvent && _debounce > TimeSpan.Zero)
            {
                try { await Task.Delay(_debounce, ct); }
                catch (OperationCanceledException) when (ct.IsCancellationRequested) { break; }
                try { while (_wakeSignal.Wait(0)) { } }
                catch (ObjectDisposedException) { break; }
                Interlocked.Exchange(ref _pendingNetworkChange, 0);
            }

            try
            {
                await ReconcileAsync(invalidateMacWifi: fromNetworkEvent, ct);
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                break;
            }
            catch (ObjectDisposedException)
            {
                break;
            }
            catch (Exception ex)
            {
                _logger?.LogWarning(ex, "Wi-Fi/VPN listener reconcile failed; will retry");
            }
        }
    }

    private void OnNetworkChanged(object? sender, EventArgs e)
    {
        Interlocked.Exchange(ref _pendingNetworkChange, 1);
        TrySignalWake();
    }

    private void TrySignalWake()
    {
        try
        {
            if (_wakeSignal.CurrentCount == 0) _wakeSignal.Release();
        }
        catch (ObjectDisposedException) { }
        catch (SemaphoreFullException) { }
    }

    private async Task<HashSet<string>> WaitForBindingsAsync(HashSet<string> expected, CancellationToken ct)
    {
        var deadline = Environment.TickCount64 + (long)_reloadSettleTimeout.TotalMilliseconds;
        var actual = ReadActualBoundHosts();
        while (!actual.SetEquals(expected) && Environment.TickCount64 < deadline)
        {
            await Task.Delay(25, ct);
            actual = ReadActualBoundHosts();
        }
        return actual;
    }

    private HashSet<string> ReadActualBoundHosts()
    {
        var addresses = _server?.Features.Get<IServerAddressesFeature>()?.Addresses;
        if (addresses is null)
            return new HashSet<string>(_configuredHosts, StringComparer.OrdinalIgnoreCase);

        for (var attempt = 0; attempt < 5; attempt++)
        {
            try
            {
                var snapshot = addresses.ToArray();
                return ParseBoundHosts(snapshot, _lanPort);
            }
            catch (InvalidOperationException)
            {
                // Kestrel mutates Addresses during async bind/unbind; retry snapshot.
                Thread.Yield();
            }
            catch (ArgumentException)
            {
                Thread.Yield();
            }
        }
        return new HashSet<string>(_configuredHosts, StringComparer.OrdinalIgnoreCase);
    }

    private void PublishStatus(LanListenerStatus before, LanListenerStatus next)
    {
        Volatile.Write(ref _status, next);

        var beforeSet = new HashSet<string>(before.BoundHosts, StringComparer.OrdinalIgnoreCase);
        var nextSet = new HashSet<string>(next.BoundHosts, StringComparer.OrdinalIgnoreCase);
        var hostsChanged = !beforeSet.SetEquals(nextSet);
        var problemChanged = !string.Equals(before.PortProblem, next.PortProblem, StringComparison.Ordinal);

        if (hostsChanged)
        {
            try { EndpointsChanged?.Invoke(); } catch { }
            var added = next.BoundHosts.Where(h => !beforeSet.Contains(h)).ToArray();
            var removed = before.BoundHosts.Where(h => !nextSet.Contains(h)).ToArray();
            if (next.BoundHosts.Count == 0)
            {
                _logger?.LogInformation("Wi-Fi/VPN listener on port {Port} has no active interfaces (removed: {Removed})",
                    _lanPort, string.Join(", ", removed));
            }
            else
            {
                _logger?.LogInformation("Wi-Fi/VPN listener updated on port {Port}: bound [{Bound}] (added: [{Added}], removed: [{Removed}])",
                    _lanPort, string.Join(", ", next.BoundHosts), string.Join(", ", added), string.Join(", ", removed));
            }
        }

        if (problemChanged && next.PortProblem is not null && next.PortProblem != "no-wifi")
        {
            _logger?.LogWarning("Wi-Fi/VPN listener on port {Port} reported port problem: {Problem}", _lanPort, next.PortProblem);
        }
        else if (problemChanged && before.PortProblem is not null && next.PortProblem is null)
        {
            _logger?.LogInformation("Wi-Fi/VPN listener on port {Port} cleared port problem ({Previous})", _lanPort, before.PortProblem);
        }
    }

    private string? ProbeSafe(IPAddress ip)
    {
        try { return _portProber(_lanPort, ip); }
        catch (Exception) { return "failed"; }
    }

    internal static bool ComputeRestartNeeded(
        bool startedEnabled,
        int startedPort,
        bool configuredEnabled,
        int configuredPort,
        bool active,
        string? portProblem,
        IReadOnlyCollection<string> boundHosts,
        IReadOnlyCollection<string> currentHosts)
    {
        if (!startedEnabled) return configuredEnabled;
        if (!configuredEnabled) return active;
        if (configuredPort != startedPort) return true;
        if (portProblem is not null) return false;
        return !active || Lan.HasUnboundAddresses(boundHosts, currentHosts);
    }

    internal static HashSet<string> ParseBoundHosts(IEnumerable<string> serverAddresses, int lanPort)
    {
        var bound = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var raw in serverAddresses)
        {
            if (!Uri.TryCreate(raw, UriKind.Absolute, out var uri)) continue;
            if (!uri.Scheme.Equals("https", StringComparison.OrdinalIgnoreCase)) continue;
            if (uri.Port != lanPort) continue;
            var hostText = uri.Host.Trim('[', ']');
            if (!IPAddress.TryParse(hostText, out var ip)) continue;
            bound.Add(ip.ToString());
        }
        return bound;
    }

    internal static string EndpointName(IPAddress ip)
    {
        var prefix = ip.AddressFamily == AddressFamily.InterNetworkV6 ? "lan-v6-" : "lan-v4-";
        return prefix + ip.ToString().Replace('.', '_').Replace(':', '_');
    }

    internal static string EndpointUrl(IPAddress ip, int port) =>
        ip.AddressFamily == AddressFamily.InterNetworkV6 ? $"https://[{ip}]:{port}" : $"https://{ip}:{port}";

    private static Dictionary<string, string> BuildEndpointMap(IEnumerable<string> hosts, int port)
    {
        var map = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var host in hosts)
        {
            if (!IPAddress.TryParse(host, out var ip)) continue;
            map[EndpointName(ip)] = EndpointUrl(ip, port);
        }
        return map;
    }

    private static List<string> NormalizeHosts(IEnumerable<string>? hosts)
    {
        var result = new List<string>();
        var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var raw in hosts ?? [])
        {
            if (string.IsNullOrWhiteSpace(raw)) continue;
            if (!IPAddress.TryParse(raw.Trim(), out var ip)) continue;
            var normalized = ip.ToString();
            if (seen.Add(normalized)) result.Add(normalized);
        }
        return result;
    }

    private static string[] SortedHosts(HashSet<string> bound, IReadOnlyList<string> preferredOrder)
    {
        if (bound.Count == 0) return [];
        var ordered = new List<string>(bound.Count);
        foreach (var host in preferredOrder)
        {
            if (bound.Contains(host) && !ordered.Contains(host, StringComparer.OrdinalIgnoreCase))
                ordered.Add(host);
        }
        foreach (var host in bound.OrderBy(h => h, StringComparer.OrdinalIgnoreCase))
        {
            if (!ordered.Contains(host, StringComparer.OrdinalIgnoreCase))
                ordered.Add(host);
        }
        return ordered.ToArray();
    }

    private static string MergeProblem(string? current, string next)
    {
        if (current is null) return next;
        // Prefer specific conflict causes ("reserved", "in-use") over generic "failed".
        if (current == "failed" && next is "in-use" or "reserved") return next;
        if (current == "in-use" && next == "reserved") return next;
        return current;
    }

    private void UnsubscribeNetworkEventsLocked()
    {
        if (!_subscribed) return;
        NetworkChange.NetworkAddressChanged -= OnNetworkChanged;
        NetworkChange.NetworkAvailabilityChanged -= OnNetworkChanged;
        _subscribed = false;
    }

    public void Dispose()
    {
        lock (_lifecycleLock)
        {
            if (_disposed) return;
            _disposed = true;
            UnsubscribeNetworkEventsLocked();
            _started = false;
            try { _loopCts?.Cancel(); } catch (ObjectDisposedException) { }
            _loopCts?.Dispose();
            _loopCts = null;
        }
        (_configuration as IDisposable)?.Dispose();
        _reconcileGate.Dispose();
        _wakeSignal.Dispose();
    }

    private sealed class LanListenerHost(
        LanListener listener,
        IServer server,
        IHostApplicationLifetime lifetime,
        ILogger<LanListener> logger) : IHostedService
    {
        private CancellationTokenRegistration _startedRegistration;

        public Task StartAsync(CancellationToken cancellationToken)
        {
            _startedRegistration = lifetime.ApplicationStarted.Register(() => listener.StartWatching(server, logger));
            return Task.CompletedTask;
        }

        public async Task StopAsync(CancellationToken cancellationToken)
        {
            await _startedRegistration.DisposeAsync();
            await listener.StopWatchingAsync();
        }
    }
}
