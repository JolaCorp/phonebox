using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace PhoneBox.Agent;

/// <summary>
/// Wi-Fi and VPN (Tailscale, Tacete, WireGuard) access. Each phone pairs with a one-time QR code: it receives the
/// PC's addresses, a device token and the SHA-256 fingerprint of a self-signed TLS certificate. Afterwards it talks
/// HTTPS to the panel port and trusts only that exact certificate (pinning), so nobody on the network can read or
/// impersonate the agent.
/// </summary>
public static class Lan
{
    /// <summary>Loads the agent's TLS certificate, creating it on first use.</summary>
    public static X509Certificate2 Certificate(string? configDir = null)
    {
        var dir = string.IsNullOrEmpty(configDir) ? AppPaths.ConfigDir : configDir;
        var certPath = Path.Combine(dir, "lan-cert.pfx");
        if (File.Exists(certPath))
        {
            AppPaths.RestrictToOwner(certPath);
            try { return X509CertificateLoader.LoadPkcs12FromFile(certPath, null, X509KeyStorageFlags.UserKeySet | X509KeyStorageFlags.Exportable); }
            catch { /* corrupt: recreate below */ }
        }
        using var key = ECDsa.Create(ECCurve.NamedCurves.nistP256);
        var req = new CertificateRequest($"CN=PhoneBox agent ({Environment.MachineName})", key, HashAlgorithmName.SHA256);
        req.CertificateExtensions.Add(new X509BasicConstraintsExtension(false, false, 0, false));
        req.CertificateExtensions.Add(new X509KeyUsageExtension(X509KeyUsageFlags.DigitalSignature, false));
        req.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension([new Oid("1.3.6.1.5.5.7.3.1")], false)); // server auth
        using var cert = req.CreateSelfSigned(DateTimeOffset.UtcNow.AddDays(-1), DateTimeOffset.UtcNow.AddYears(20));
        Directory.CreateDirectory(dir);
        using (var dst = AppPaths.CreatePrivate(certPath)) dst.Write(cert.Export(X509ContentType.Pfx));
        // Re-import so Windows TLS (SChannel) gets a persisted key.
        return X509CertificateLoader.LoadPkcs12FromFile(certPath, null, X509KeyStorageFlags.UserKeySet | X509KeyStorageFlags.Exportable);
    }

    public static string Fingerprint(X509Certificate2 cert) => Convert.ToHexString(SHA256.HashData(cert.RawData)).ToLowerInvariant();

    /// <summary>
    /// The agent runs as a systemd or launchd service, which restarts it on its own: started by systemd (its parent is the
    /// service manager, and INVOCATION_ID names the unit's run) or by launchd (its parent is launchd, PID 1, and
    /// XPC_SERVICE_NAME holds the job's label; a Terminal shell has "0" there). A marker inherited by a shell does not count,
    /// as the shell is the parent then. Never on Windows, where the agent starts at sign-in and nothing restarts it.
    /// </summary>
    internal static bool RunsUnderSupervisor(Func<string, string?>? env = null, Func<string?>? parentName = null)
    {
        if (OperatingSystem.IsWindows()) return false;
        env ??= Environment.GetEnvironmentVariable;
        parentName ??= ParentName;
        if (OperatingSystem.IsMacOS())
            return env("XPC_SERVICE_NAME") is { Length: > 0 } name && name != "0" && parentName() == "launchd";
        return !string.IsNullOrEmpty(env("INVOCATION_ID")) && parentName() == "systemd";
    }

    /// <summary>The name of the process that started the agent (Linux: /proc; macOS: PID 1 is launchd), or null.</summary>
    private static string? ParentName()
    {
        try
        {
            var ppid = getppid();
            if (OperatingSystem.IsMacOS()) return ppid == 1 ? "launchd" : null;
            return File.ReadAllText($"/proc/{ppid}/comm").Trim();
        }
        catch { return null; }
    }

    [System.Runtime.InteropServices.DllImport("libc")]
    private static extern int getppid();

    /// <summary>
    /// Why a port cannot be opened on <paramref name="address"/> (every interface by default), or null when it can:
    /// "reserved" (access denied: a port range Windows keeps for itself, or a program that holds the port exclusively),
    /// "in-use" (another program listens on it) or "failed". Checked before the agent starts listening, so a bad Wi-Fi
    /// port turns Wi-Fi off instead of stopping the whole agent, and a taken local port is explained (#710).
    /// </summary>
    public static string? PortProblem(int port, IPAddress? address = null)
    {
        try
        {
            // disposed also when Start fails in Bind (a supervised start probes again every five seconds)
            var probe = new TcpListener(address ?? IPAddress.Any, port);
            try { probe.Start(); }
            finally { probe.Dispose(); }
            return null;
        }
        catch (SocketException ex)
        {
            return ex.SocketErrorCode switch
            {
                SocketError.AccessDenied => "reserved",
                SocketError.AddressAlreadyInUse => "in-use",
                _ => "failed",
            };
        }
    }

    internal static bool AcceptedExtraAddress(IPAddress address)
    {
        if (address.AddressFamily != AddressFamily.InterNetwork) return false;
        var b = address.GetAddressBytes();
        return b[0] == 10
            || (b[0] == 172 && b[1] is >= 16 and <= 31)
            || (b[0] == 192 && b[1] == 168)
            || (b[0] == 100 && b[1] is >= 64 and <= 127);
    }

    /// <summary>The phone reads at most this many addresses from the pairing details.</summary>
    internal const int MaxHosts = 8;

    /// <summary>Configured extras kept, so at least two detected addresses still fit within <see cref="MaxHosts"/>.</summary>
    internal const int MaxExtraHosts = 6;

    /// <summary>The configured extra addresses: private LAN and Tailscale IPv4 only, without duplicates, at most <see cref="MaxExtraHosts"/>.</summary>
    internal static List<string> NormalizeExtraHosts(IEnumerable<string>? hosts)
    {
        var result = new List<string>();
        foreach (var host in hosts ?? [])
        {
            if (host is null) continue;
            if (!IPAddress.TryParse(host.Trim(), out var address) || !AcceptedExtraAddress(address)) continue;
            var normalized = address.ToString();
            if (!result.Contains(normalized)) result.Add(normalized);
            if (result.Count == MaxExtraHosts) break;
        }
        return result;
    }

    /// <summary>
    /// The addresses offered to the phone: the configured extras first (at most <see cref="MaxExtraHosts"/>), then the
    /// detected private LAN addresses, then Tailscale, at most <see cref="MaxHosts"/> in all. The extras never fill the
    /// whole list, so a detected address is always offered when there is one, and a detected Tailscale address keeps the
    /// last place when the LAN addresses would push it out: a phone away from home may reach only that one.
    /// </summary>
    internal static IReadOnlyList<string> MergeAddresses(IReadOnlyList<string> lan,
        IReadOnlyList<string> tailscale, IEnumerable<string>? extraHosts)
    {
        var extras = NormalizeExtraHosts(extraHosts);
        var detected = lan.Concat(tailscale).Where(a => !extras.Contains(a)).Distinct().Take(MaxHosts - extras.Count).ToList();
        var vpn = tailscale.FirstOrDefault(a => !extras.Contains(a));
        if (vpn is not null && detected.Count > 1 && !detected.Contains(vpn)) detected[^1] = vpn;
        return extras.Concat(detected).ToList();
    }

    // Darwin can report Wi-Fi as Ethernet. Match the actual hardware port instead of guessing en0.
    // Cached with a short retry window when empty/failed so early-boot or transient networksetup failures
    // never leave Wi-Fi adapters permanently unrecognized for the lifetime of the process.
    private static readonly IReadOnlySet<string> EmptyStringSet = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    private static readonly MacWifiCache MacWifi = new(QueryMacWifiDevices);

    internal static void InvalidateMacWifiCache() => MacWifi.Invalidate();

    internal static bool TryParseMacWifiDevices(string output, out HashSet<string> devices)
    {
        devices = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        var sawHardwarePort = false;
        var wifi = false;
        foreach (var raw in output.Split('\n'))
        {
            var line = raw.Trim();
            if (line.Length == 0) { wifi = false; continue; }
            if (line.StartsWith("Hardware Port:", StringComparison.Ordinal))
            {
                sawHardwarePort = true;
                wifi = line.Equals("Hardware Port: Wi-Fi", StringComparison.Ordinal);
            }
            else if (wifi && line.StartsWith("Device:", StringComparison.Ordinal))
            {
                var dev = line["Device:".Length..].Trim();
                if (dev.Length > 0) devices.Add(dev);
            }
        }
        return sawHardwarePort;
    }

    private static (bool Ok, HashSet<string> Devices) QueryMacWifiDevices()
    {
        if (!OperatingSystem.IsMacOS())
            return (true, new HashSet<string>(StringComparer.OrdinalIgnoreCase));
        var result = ToolProcess.RunAsync(new("/usr/sbin/networksetup", "-listallhardwareports"),
            TimeSpan.FromSeconds(3), CancellationToken.None).GetAwaiter().GetResult();
        if (result.ExitCode != 0 || !TryParseMacWifiDevices(result.Output, out var devices))
            return (false, new HashSet<string>(StringComparer.OrdinalIgnoreCase));
        return (true, devices);
    }

    private static IReadOnlySet<string> GetMacWifiDevices() =>
        OperatingSystem.IsMacOS() ? MacWifi.Get() : EmptyStringSet;

    internal sealed class MacWifiCache(
        Func<(bool Ok, HashSet<string> Devices)> query,
        Func<long>? clockMs = null,
        long nonEmptyTtlMs = 60_000,
        long emptyRetryMs = 5_000)
    {
        private readonly Lock _lock = new();
        private readonly Func<long> _clockMs = clockMs ?? (() => Environment.TickCount64);
        private HashSet<string> _devices = new(StringComparer.OrdinalIgnoreCase);
        private long _expiresAtMs = long.MinValue;
        private bool _hasValue;

        public IReadOnlySet<string> Get()
        {
            var now = _clockMs();
            lock (_lock)
            {
                if (_hasValue && now < _expiresAtMs)
                    return _devices;
                var (ok, fresh) = QuerySafe();
                var finishedAt = _clockMs();
                if (ok)
                {
                    _devices = fresh;
                    _hasValue = true;
                    _expiresAtMs = finishedAt + (_devices.Count > 0 ? nonEmptyTtlMs : emptyRetryMs);
                }
                else
                {
                    // Preserve any previously discovered Wi-Fi interfaces across transient failures and retry soon.
                    _hasValue = true;
                    _expiresAtMs = finishedAt + emptyRetryMs;
                }
                return _devices;
            }
        }

        public void Invalidate()
        {
            lock (_lock)
            {
                _expiresAtMs = long.MinValue;
            }
        }

        private (bool Ok, HashSet<string> Devices) QuerySafe()
        {
            try { return query(); }
            catch (Exception) { return (false, new HashSet<string>(StringComparer.OrdinalIgnoreCase)); }
        }
    }

    /// <summary>Snapshot of an up, non-loopback network adapter used to select Wi-Fi and VPN panel hosts.</summary>
    internal readonly record struct AdapterAddressInfo(string Name, string Description, NetworkInterfaceType Type,
        bool HasIpv4Gateway, IReadOnlyList<IPAddress> UnicastAddresses);

    internal static bool IsPrivateIpv4(IPAddress ip)
    {
        if (ip.AddressFamily != AddressFamily.InterNetwork) return false;
        var b = ip.GetAddressBytes();
        return b[0] == 10 || (b[0] == 172 && b[1] is >= 16 and <= 31) || (b[0] == 192 && b[1] == 168);
    }

    internal static bool IsCgnatVpnIpv4(IPAddress ip)
    {
        if (ip.AddressFamily != AddressFamily.InterNetwork) return false;
        var b = ip.GetAddressBytes();
        return b[0] == 100 && b[1] is >= 64 and <= 127;
    }

    internal static bool IsPrivateWifi(NetworkInterfaceType type, IPAddress ip) =>
        type == NetworkInterfaceType.Wireless80211 && IsPrivateIpv4(ip);

    internal static bool IsExcludedVirtualName(string name)
    {
        if (string.IsNullOrWhiteSpace(name)) return false;
        foreach (var prefix in new[]
                 { "lo", "docker", "br-", "veth", "virbr", "podman", "cni", "cilium", "flannel", "bridge", "awdl", "llw", "anpi", "ap", "gif", "stf" })
        {
            if (name.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return true;
        }
        return false;
    }

    internal static bool IsVpnTunnelAdapter(string name, string description, NetworkInterfaceType type)
    {
        if (IsExcludedVirtualName(name) || ShouldSkipAdapter(description + " " + name, hasIpv4Gateway: false)) return false;
        if (type == NetworkInterfaceType.Tunnel) return true;
        foreach (var prefix in new[] { "utun", "wg", "tailscale", "tacete", "tun", "binteca" })
        {
            if (name.StartsWith(prefix, StringComparison.OrdinalIgnoreCase)) return true;
        }
        var combined = description + " " + name;
        foreach (var token in new[] { "wireguard", "tailscale", "tacete", "wintun", "headscale" })
        {
            if (combined.Contains(token, StringComparison.OrdinalIgnoreCase)) return true;
        }
        return false;
    }

    internal static bool IsAllowedPanelAddress(string name, string description, NetworkInterfaceType type, IPAddress ip)
    {
        if (type == NetworkInterfaceType.Wireless80211) return IsPrivateIpv4(ip);
        if (IsVpnTunnelAdapter(name, description, type)) return IsPrivateIpv4(ip) || IsCgnatVpnIpv4(ip);
        return false;
    }

    internal static (IReadOnlyList<string> Wifi, IReadOnlyList<string> Vpn) SplitAddresses(IEnumerable<AdapterAddressInfo> interfaces)
    {
        var wifi = new List<string>();
        var cgnatVpn = new List<string>();
        var privateVpn = new List<string>();
        foreach (var ni in interfaces)
        {
            if (ni.Type == NetworkInterfaceType.Wireless80211)
            {
                foreach (var ip in ni.UnicastAddresses)
                    if (IsPrivateIpv4(ip)) wifi.Add(ip.ToString());
                continue;
            }
            if (!IsVpnTunnelAdapter(ni.Name, ni.Description, ni.Type)) continue;
            foreach (var ip in ni.UnicastAddresses)
            {
                if (IsCgnatVpnIpv4(ip)) cgnatVpn.Add(ip.ToString());
                else if (IsPrivateIpv4(ip)) privateVpn.Add(ip.ToString());
            }
        }
        return (wifi.Distinct().ToList(), cgnatVpn.Concat(privateVpn).Distinct().ToList());
    }

    private static List<AdapterAddressInfo> SnapshotInterfaces()
    {
        var interfaces = new List<AdapterAddressInfo>();
        var macWifi = GetMacWifiDevices();
        foreach (var ni in NetworkInterface.GetAllNetworkInterfaces())
        {
            if (ni.OperationalStatus != OperationalStatus.Up || ni.NetworkInterfaceType == NetworkInterfaceType.Loopback) continue;
            var type = macWifi.Contains(ni.Name) ? NetworkInterfaceType.Wireless80211 : ni.NetworkInterfaceType;
            var props = ni.GetIPProperties();
            var hasGateway = props.GatewayAddresses.Any(g => g.Address.AddressFamily == AddressFamily.InterNetwork);
            interfaces.Add(new AdapterAddressInfo(ni.Name, ni.Description, type, hasGateway,
                props.UnicastAddresses.Select(ua => ua.Address).ToArray()));
        }
        return interfaces;
    }

    public static IReadOnlyList<string> Addresses() => Addresses(SnapshotInterfaces());

    internal static IReadOnlyList<string> Addresses(IEnumerable<AdapterAddressInfo> interfaces)
    {
        var (wifi, vpn) = SplitAddresses(interfaces);
        return MergeAddresses(wifi, vpn, null);
    }

    public static IReadOnlyList<string> AdvertisedAddresses(IEnumerable<string>? extraHosts)
    {
        var (wifi, vpn) = SplitAddresses(SnapshotInterfaces());
        return MergeAddresses(wifi, vpn, extraHosts);
    }

    internal static bool HasUnboundAddresses(IEnumerable<string> boundHosts, IEnumerable<string> currentHosts)
    {
        var bound = boundHosts as IReadOnlySet<string> ?? new HashSet<string>(boundHosts, StringComparer.OrdinalIgnoreCase);
        foreach (var host in currentHosts)
            if (!bound.Contains(host)) return true;
        return false;
    }

    /// <summary>
    /// Virtual adapters (Hyper-V, WSL, VMware, Bluetooth PAN) are skipped unless one owns an IPv4 default
    /// gateway: a Hyper-V external switch takes over the physical NIC's address and route, so dropping it
    /// would leave the pairing link with no usable host. Host-only and NAT virtual adapters have no
    /// gateway, so they are skipped as before.
    /// </summary>
    internal static bool ShouldSkipAdapter(string desc, bool hasIpv4Gateway) =>
        !hasIpv4Gateway && (desc.Contains("Virtual", StringComparison.OrdinalIgnoreCase) || desc.Contains("vEthernet", StringComparison.OrdinalIgnoreCase)
            || desc.Contains("Hyper-V", StringComparison.OrdinalIgnoreCase) || desc.Contains("WSL", StringComparison.OrdinalIgnoreCase)
            || desc.Contains("VMware", StringComparison.OrdinalIgnoreCase) || desc.Contains("Bluetooth", StringComparison.OrdinalIgnoreCase));

    public static bool Matches(string? header, string token)
    {
        if (header is null || !header.StartsWith("Bearer ", StringComparison.Ordinal)) return false;
        var given = System.Text.Encoding.UTF8.GetBytes(header[7..]);
        var expected = System.Text.Encoding.UTF8.GetBytes(token);
        return CryptographicOperations.FixedTimeEquals(given, expected);
    }

    public static bool MatchesQuery(string? given, string token) =>
        !string.IsNullOrEmpty(given) && CryptographicOperations.FixedTimeEquals(
            System.Text.Encoding.UTF8.GetBytes(given), System.Text.Encoding.UTF8.GetBytes(token));

    /// <summary>Endpoints the phone may use over Wi-Fi. Settings, tests and pairing stay local-only.</summary>
    public static bool AllowedOverLan(PathString path) =>
        path == "/api/controls/spotify/state" || path.StartsWithSegments("/api/controls/spotify/action")
        // Spotify library widget (#1283)
        || path == "/api/controls/spotify/library"
        || path == "/api/controls/plex/state" || path.StartsWithSegments("/api/controls/plex/action")
        || path == "/api/controls/state" || path == "/api/controls/levels" || path == "/api/controls/listen" || path.StartsWithSegments("/api/controls/radio-logo") || path.StartsWithSegments("/api/controls/command") || path.StartsWithSegments("/api/controls/obs")
        || path.StartsWithSegments("/api/state") || path.StartsWithSegments("/api/config") || path.StartsWithSegments("/api/art")
        || path.StartsWithSegments("/api/media") || path.StartsWithSegments("/api/volume") || path.StartsWithSegments("/api/quotas")
        || path == "/api/stocks" || path == "/api/stocks/minutes"
        || path == "/api/guba"
        // Home Assistant voice is a paired-phone action. The URL and token stay on this computer; recognized speech
        // is sent as free text to the local Agent and then to this user's Home Assistant conversation API. /api/ha/test
        // stays local; this is the paired phone operation that needs the allow-list entry.
        || path == "/api/conversation/process"
        // the Synced lyrics widget: the playing track's lyrics (LRCLIB is asked only for a widget with its lookup on)
        || path == "/api/lyrics" || path == "/api/wallpaper" || path == "/api/font" || path == "/api/llamaswap"
        // a plugin's bundle (#40): its widget documents, declared reads and strings, served only for a plugin that is on, whose
        // files match what the user approved and that a widget on an enabled page uses, with one uniform 404 otherwise. An
        // exact path: /api/plugins/* (installing, approving, switching) stays local
        || path == "/api/plugin"
        // the Pet widget's characters: a character's frame list and its PNG frames (read-only, <config dir>/pets); the
        // list of characters (/api/pets itself) stays local
        || (path.StartsWithSegments("/api/pets") && path != "/api/pets" && path != "/api/pets/")
        // the MQTT widget: the connection's state, the time of its last message and a kind of error, nothing else (never the
        // broker, the user name or a topic), and its actions, sent by id (the topics and payloads are set on this computer;
        // the agent runs an action only for a widget that lists it with its control option on). The values come through the
        // push store; /api/mqtt/test stays local
        || path == "/api/mqtt/status" || path.StartsWithSegments("/api/mqtt/action")
        // the Klipper printer widget: the printers' names, connection states and print states (read-only; /api/klipper/test stays local)
        || path == "/api/klipper"
        // the GitHub stars widget: repository names, star counts and their changes (read-only)
        || path == "/api/github-stars"
        // the Bambu printer widget: the printers' names, connection states and reports (read-only; /api/bambu/test stays local)
        || path == "/api/bambu"
        // a printer's camera: the picture of the printer a Bambu widget names (the address and the code stay on the computer)
        || path == "/api/bambu/camera"
        // the OctoPrint printer widget: the printers' names, connection states and print states (read-only; /api/octoprint/test stays local)
        || path == "/api/octoprint"
        // the Website status widget: each site's id, name and last result (read-only; never the address; /api/websites/test stays local)
        || path == "/api/websites"
        // the Task board widget: card titles, due dates, board, list and label names (read-only; never the key, the token or a
        // link), and opening a card on the PC by id, which the agent checks against the widget's own option and its own list
        || path == "/api/trello" || path == "/api/trello/open"
        // the Gitea widget: the pull requests' repository, number, title, author and CI state (read-only; never the address
        // or the token)
        || path == "/api/gitea"
        // the Mail widget: each account's name and unread counts (read-only; never the server, user name or password;
        // /api/mail/test stays local)
        || path == "/api/mail"
        // the Jellyfin widget: titles, progress and who plays on what (read-only; never the address or the key), and a poster
        // by an id from that answer, so the phone never talks to the server itself; /api/jellyfin/test stays local
        || path == "/api/jellyfin" || path == "/api/jellyfin/poster"
        // the Computer time widget: the totals and the top apps' names that one widget shows (read-only; off unless switched
        // on in Settings). The list of all recorded apps and Clear, /api/computer-time/apps and /clear, stay local
        || path == "/api/computer-time"
        // the phone app's own update for a phone without a USB data connection (#1274): the APK of the latest release, as
        // checked against its SHA256SUMS, only for an Android app older than it. No parameters, so nothing else is served
        || path == "/api/app/apk"
        || path.StartsWithSegments("/api/work") || path.StartsWithSegments("/api/procs") || path.StartsWithSegments("/api/run")
        || path.StartsWithSegments("/api/apps") || path.StartsWithSegments("/api/shortcuts/icon") || path.StartsWithSegments("/api/sound") || path.StartsWithSegments("/api/console") || path == "/api/dictate"
        // the Steam library widget: the list of installed games, an installed game's cover (the tiles' <img>), and starting a
        // game (off unless the asking widget, on an enabled page, allows it). /api/steam/games, the settings page's picker, stays local.
        || path == "/api/steam/library" || path == "/api/steam/cover" || path == "/api/steam/launch"
        || path.StartsWithSegments("/api/widget") || path.StartsWithSegments("/api/calendar") || path.StartsWithSegments("/api/feeds") || path.StartsWithSegments("/api/photos") || path == "/api/camera" || path == "/api/spectrum" || path.StartsWithSegments("/api/docker") || path.StartsWithSegments("/api/obs") || path.StartsWithSegments("/api/discord") || path == "/api/steam" || path == "/api/steam/avatar" || path == "/api/slack" || path == "/api/slack/refresh" || path.StartsWithSegments("/api/batteries") || path.StartsWithSegments("/api/clipboard") || path.StartsWithSegments("/api/ha/states") || path.StartsWithSegments("/api/ha/toggle") || path.StartsWithSegments("/api/approvals") || path.StartsWithSegments("/api/rules/pause") || path.StartsWithSegments("/api/phone/battery") || path.StartsWithSegments("/api/stream") || path.StartsWithSegments("/api/trackpad") || path == "/api/pair/claim" || path == "/api/wake/macs" || path == "/api/bridge/clipboard" || path == "/api/bridge/stream" || path == "/api/bridge/notification" || IsWebhook(path);

    /// <summary>
    /// The one Wi-Fi path that needs no key: a phone pairing without USB trades a one-time code for it (see
    /// <see cref="PairingCodes"/>). The endpoint checks the code; everything else still needs the paired key.
    /// </summary>
    public static bool IsPairingClaim(string method, PathString path) => method == "POST" && path == "/api/pair/claim";

    /// <summary>The webhook API: other machines on the network (or Tailscale) may push data with the same token.</summary>
    public static bool IsWebhook(PathString path) =>
        path.StartsWithSegments("/api/push") || path.StartsWithSegments("/api/notify")
        || path.StartsWithSegments("/api/goto") || path.StartsWithSegments("/api/refresh")
        // Copilot CLI remote approval: the bridge registers, polls and cancels its request; only the phone decides
        || IsCopilotBridge(path);

    /// <summary>The Copilot bridge's own paths: register (the endpoint), read and cancel by id. The audit <c>/history</c> stays local.</summary>
    private static bool IsCopilotBridge(PathString path)
    {
        if (path == CopilotApprovals.Endpoint) return true;
        if (!path.StartsWithSegments(CopilotApprovals.Endpoint, out var rest)) return false;
        var id = rest.Value![1..];
        return id.Length > 0 && !id.Contains('/') && !id.Equals("history", StringComparison.OrdinalIgnoreCase);
    }

    // A panel cannot reuse its credential with another installation's ID.
    internal static string? DeviceToken(LanConfig lan, string? id)
    {
        if (!PhoneRegistry.IsValidId(id) || string.IsNullOrEmpty(lan.PanelKey)) return null;
        var utf8 = System.Text.Encoding.UTF8;
        return Convert.ToHexStringLower(HMACSHA256.HashData(utf8.GetBytes(lan.PanelKey), utf8.GetBytes(id!)));
    }

    internal enum LanAccess { Denied, Phone, Webhook, PairingClaim }

    internal static LanAccess AuthorizeRequest(LanConfig lan, string method, PathString path, string origin, string? authorization, string? queryToken, string? deviceId = null)
    {
        if (!lan.Enabled || origin != "" || !AllowedOverLan(path)) return LanAccess.Denied;
        // A hand-edited config can give both keys the same value. Every webhook sender then holds the phone key too,
        // and the agent cannot tell them apart, so that value is not trusted as a phone key until one of them changes.
        var sharedKey = string.Equals(lan.Token, lan.WebhookToken, StringComparison.Ordinal);
        if (!sharedKey && !string.IsNullOrEmpty(lan.Token) && Matches(authorization, lan.Token)) return LanAccess.Phone;
        if (DeviceToken(lan, deviceId) is { } token && token != lan.WebhookToken && Matches(authorization, token))
            return LanAccess.Phone;
        if (IsWebhook(path) && !string.IsNullOrEmpty(lan.WebhookToken)
            && (Matches(authorization, lan.WebhookToken) || MatchesQuery(queryToken, lan.WebhookToken)))
            return LanAccess.Webhook;
        if (IsPairingClaim(method, path)) return LanAccess.PairingClaim;
        return LanAccess.Denied;
    }

    public static IPAddress Any => IPAddress.Any;
}
