using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Security.Cryptography.X509Certificates;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using PhoneBox.Agent;
using Xunit;

public sealed class DynamicLanListenerTests
{
    private static int FreePort(IPAddress? address = null)
    {
        using var listener = new TcpListener(address ?? IPAddress.Loopback, 0);
        listener.Start();
        return ((IPEndPoint)listener.LocalEndpoint).Port;
    }

    private static bool CanBind(IPAddress address, int port)
    {
        try
        {
            using var listener = new TcpListener(address, port);
            listener.Start();
            return true;
        }
        catch (SocketException)
        {
            return false;
        }
    }

    private static (int LocalPort, int LanPort) ReserveDistinctPorts(params IPAddress[] lanAddresses)
    {
        for (var attempt = 0; attempt < 20; attempt++)
        {
            var local = FreePort(IPAddress.Loopback);
            var lan = FreePort(IPAddress.Loopback);
            if (local == lan) continue;
            if (lanAddresses.All(ip => CanBind(ip, lan))) return (local, lan);
        }
        throw new InvalidOperationException("Could not find distinct free local and LAN ports");
    }

    private static HttpClient CreatePinnedClient(X509Certificate2 expectedCert, out List<string> seenThumbprints)
    {
        var seen = new List<string>();
        seenThumbprints = seen;
        var expected = expectedCert.Thumbprint;
        return new HttpClient(new SocketsHttpHandler
        {
            UseProxy = false,
            PooledConnectionLifetime = TimeSpan.Zero,
            SslOptions =
            {
                RemoteCertificateValidationCallback = (_, cert, _, _) =>
                {
                    if (cert is null) return false;
                    var hash = cert.GetCertHashString();
                    lock (seen) seen.Add(hash);
                    return string.Equals(hash, expected, StringComparison.OrdinalIgnoreCase);
                },
            },
        }) { Timeout = TimeSpan.FromSeconds(10) };
    }

    private static async Task<WebApplication> StartTestAppAsync(
        int localPort,
        LanListener lanListener,
        string environmentName = "Production",
        Action<WebApplication>? mapExtra = null)
    {
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions
        {
            EnvironmentName = environmentName,
        });
        builder.Logging.ClearProviders();
        builder.WebHost.ConfigureKestrel(k =>
        {
            k.Listen(IPAddress.Loopback, localPort);
            lanListener.ConfigureKestrel(k);
        });
        lanListener.Register(builder.Services);
        var app = builder.Build();
        app.MapGet("/ping", (HttpContext ctx) => Results.Text($"{ctx.Request.Scheme}:{ctx.Connection.LocalIpAddress}:{ctx.Connection.LocalPort}"));
        mapExtra?.Invoke(app);
        await app.StartAsync();
        return app;
    }

    [Fact]
    public void MacWifiParserFindsWifiDevicesAndRejectsFailureOutput()
    {
        const string sample = """
            Hardware Port: Ethernet Adapter (en4)
            Device: en4
            Ethernet Address: 00:11:22:33:44:55

            Hardware Port: Wi-Fi
            Device: en0
            Ethernet Address: aa:bb:cc:dd:ee:ff

            Hardware Port: Thunderbolt Bridge
            Device: bridge0
            Ethernet Address: 11:22:33:44:55:66

            Hardware Port: Wi-Fi
            Device: en7
            Ethernet Address: 66:77:88:99:aa:bb
            """;

        Assert.True(Lan.TryParseMacWifiDevices(sample, out var devices));
        Assert.Equal(["en0", "en7"], devices.OrderBy(d => d, StringComparer.OrdinalIgnoreCase));

        Assert.True(Lan.TryParseMacWifiDevices("Hardware Port: USB 10/100/1000 LAN\r\nDevice: en5\r\n", out var ethernetOnly));
        Assert.Empty(ethernetOnly);

        // Failure output with no Hardware Port entries (e.g. early-boot Security/Authorization error) must not look like success.
        Assert.False(Lan.TryParseMacWifiDevices("AuthorizationCreate() failed: -60008\n", out var failed));
        Assert.Empty(failed);
        Assert.False(Lan.TryParseMacWifiDevices("", out var empty));
        Assert.Empty(empty);
    }

    [Fact]
    public void MacWifiCacheDoesNotPermanentlyCacheEmptyOrFailedResult()
    {
        long now = 1_000;
        var calls = 0;
        var phase = 0;
        var cache = new Lan.MacWifiCache(
            query: () =>
            {
                calls++;
                return phase switch
                {
                    0 => throw new TimeoutException("networksetup timed out at boot"),
                    1 => (true, new HashSet<string>(StringComparer.OrdinalIgnoreCase)),
                    _ => (true, new HashSet<string>(["en0"], StringComparer.OrdinalIgnoreCase)),
                };
            },
            clockMs: () => now,
            nonEmptyTtlMs: 60_000,
            emptyRetryMs: 5_000);

        // Initial boot failure returns empty and retries after emptyRetryMs (not cached forever).
        Assert.Empty(cache.Get());
        Assert.Equal(1, calls);
        now += 4_999;
        Assert.Empty(cache.Get());
        Assert.Equal(1, calls);

        // After 5s retry window, valid empty result is also retried after emptyRetryMs (e.g. dongle attached later).
        phase = 1;
        now += 1;
        Assert.Empty(cache.Get());
        Assert.Equal(2, calls);

        phase = 2;
        now += 5_000;
        Assert.Equal(["en0"], cache.Get().ToArray());
        Assert.Equal(3, calls);

        // Non-empty result stays cached for nonEmptyTtlMs without spawning networksetup again.
        now += 59_999;
        Assert.Equal(["en0"], cache.Get().ToArray());
        Assert.Equal(3, calls);

        now += 1;
        Assert.Equal(["en0"], cache.Get().ToArray());
        Assert.Equal(4, calls);
    }

    [Fact]
    public void MacWifiCachePreservesKnownDevicesAcrossTransientFailureAndRefreshesOnInvalidate()
    {
        long now = 10_000;
        var calls = 0;
        var mode = "ok1";
        var cache = new Lan.MacWifiCache(
            query: () =>
            {
                calls++;
                return mode switch
                {
                    "ok1" => (true, new HashSet<string>(["en0"], StringComparer.OrdinalIgnoreCase)),
                    "fail" => (false, new HashSet<string>(StringComparer.OrdinalIgnoreCase)),
                    _ => (true, new HashSet<string>(["en0", "en7"], StringComparer.OrdinalIgnoreCase)),
                };
            },
            clockMs: () => now,
            nonEmptyTtlMs: 60_000,
            emptyRetryMs: 5_000);

        Assert.Equal(["en0"], cache.Get().ToArray());
        Assert.Equal(1, calls);

        // Invalidate forces immediate refresh; transient failure preserves known Wi-Fi device and schedules short retry.
        mode = "fail";
        cache.Invalidate();
        Assert.Equal(["en0"], cache.Get().ToArray());
        Assert.Equal(2, calls);

        mode = "ok2";
        now += 5_000;
        Assert.Equal(["en0", "en7"], cache.Get().OrderBy(x => x).ToArray());
        Assert.Equal(3, calls);
    }

    [Theory]
    [InlineData("Production")]
    [InlineData("Development")]
    public async Task KestrelStartsWithoutWifiAndDynamicallyBindsWithPinnedCertWhenAddressAppears(string environmentName)
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-empty-");
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            var (localPort, lanPort) = ReserveDistinctPorts(IPAddress.Loopback);
            string[] currentAddresses = [];
            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => currentAddresses,
                pollInterval: TimeSpan.FromMinutes(10),
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            Assert.False(lanListener.IsActive);
            Assert.Equal("no-wifi", lanListener.Status().PortProblem);
            Assert.Empty(lanListener.Status().BoundHosts);

            await using var app = await StartTestAppAsync(localPort, lanListener, environmentName);
            using var http = CreatePinnedClient(cert, out var seenThumbprints);

            // Local settings listener works while LAN HTTPS port is still unbound.
            Assert.Equal($"http:127.0.0.1:{localPort}", await http.GetStringAsync($"http://127.0.0.1:{localPort}/ping"));
            await Assert.ThrowsAnyAsync<HttpRequestException>(() => http.GetAsync($"https://127.0.0.1:{lanPort}/ping"));

            // Wi-Fi/VPN address appears after startup -> Kestrel binds dynamically with lanCert.
            currentAddresses = ["127.0.0.1"];
            var status = await lanListener.ReconcileAsync();
            Assert.True(status.Active);
            Assert.Null(status.PortProblem);
            Assert.Equal(["127.0.0.1"], status.BoundHosts);
            Assert.False(LanListener.ComputeRestartNeeded(true, lanPort, true, lanPort, status.Active, status.PortProblem, status.BoundHosts, currentAddresses));

            var httpsReply = await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping");
            Assert.Equal($"https:127.0.0.1:{lanPort}", httpsReply);
            Assert.NotEmpty(seenThumbprints);
            Assert.All(seenThumbprints, fp => Assert.Equal(cert.Thumbprint, fp, ignoreCase: true));

            // Loopback settings port remained untouched.
            Assert.Equal($"http:127.0.0.1:{localPort}", await http.GetStringAsync($"http://127.0.0.1:{localPort}/ping"));

            await app.StopAsync();
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task KestrelDynamicallySwapsAddressesWithoutDroppingLoopbackOrUnchangedListeners()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-swap-");
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            var ipv6Available = CanBind(IPAddress.IPv6Loopback, 0);
            var (localPort, lanPort) = ipv6Available
                ? ReserveDistinctPorts(IPAddress.Loopback, IPAddress.IPv6Loopback)
                : ReserveDistinctPorts(IPAddress.Loopback);

            string[] currentAddresses = ["127.0.0.1"];
            var streamConnected = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
            var releaseStream = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => currentAddresses,
                pollInterval: TimeSpan.FromMinutes(10),
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            await using var app = await StartTestAppAsync(localPort, lanListener, mapExtra: a =>
            {
                a.MapGet("/stream-hold", async (HttpResponse res, CancellationToken ct) =>
                {
                    res.ContentType = "text/plain";
                    await res.WriteAsync("part1\n", ct);
                    await res.Body.FlushAsync(ct);
                    streamConnected.TrySetResult();
                    await releaseStream.Task.WaitAsync(ct);
                    await res.WriteAsync("part2\n", ct);
                    await res.Body.FlushAsync(ct);
                });
            });
            using var http = CreatePinnedClient(cert, out _);

            Assert.Equal($"https:127.0.0.1:{lanPort}", await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping"));

            if (ipv6Available)
            {
                // IPv6 loopback is not bound yet.
                await Assert.ThrowsAnyAsync<HttpRequestException>(() => http.GetAsync($"https://[::1]:{lanPort}/ping"));

                // Open a live stream on 127.0.0.1 BEFORE adding [::1] to prove unchanged endpoints stay alive.
                using var streamReq = await http.GetAsync($"https://127.0.0.1:{lanPort}/stream-hold", HttpCompletionOption.ResponseHeadersRead);
                streamReq.EnsureSuccessStatusCode();
                await streamConnected.Task.WaitAsync(TimeSpan.FromSeconds(5));

                // Add [::1] alongside 127.0.0.1.
                currentAddresses = ["127.0.0.1", "::1"];
                var both = await lanListener.ReconcileAsync();
                Assert.True(both.Active);
                Assert.Null(both.PortProblem);
                Assert.Equal(["127.0.0.1", "::1"], both.BoundHosts);
                Assert.Equal($"https:::1:{lanPort}", await http.GetStringAsync($"https://[::1]:{lanPort}/ping"));

                // Existing stream on 127.0.0.1 completes cleanly after reload.
                releaseStream.TrySetResult();
                var body = await streamReq.Content.ReadAsStringAsync();
                Assert.Equal("part1\npart2\n", body);

                // Swap to [::1] only (simulates old Wi-Fi IP disappearing while VPN IP remains).
                currentAddresses = ["::1"];
                var swapped = await lanListener.ReconcileAsync();
                Assert.True(swapped.Active);
                Assert.Null(swapped.PortProblem);
                Assert.Equal(["::1"], swapped.BoundHosts);
                Assert.False(Lan.HasUnboundAddresses(swapped.BoundHosts, currentAddresses));
                await Assert.ThrowsAnyAsync<HttpRequestException>(() => http.GetAsync($"https://127.0.0.1:{lanPort}/ping"));
                Assert.Equal($"https:::1:{lanPort}", await http.GetStringAsync($"https://[::1]:{lanPort}/ping"));
            }

            // Drop all LAN/VPN addresses -> LAN port closes, loopback stays healthy, status reports no-wifi.
            currentAddresses = [];
            var dropped = await lanListener.ReconcileAsync();
            Assert.False(dropped.Active);
            Assert.Empty(dropped.BoundHosts);
            Assert.Equal("no-wifi", dropped.PortProblem);
            Assert.False(LanListener.ComputeRestartNeeded(true, lanPort, true, lanPort, dropped.Active, dropped.PortProblem, dropped.BoundHosts, currentAddresses));
            Assert.Equal($"http:127.0.0.1:{localPort}", await http.GetStringAsync($"http://127.0.0.1:{localPort}/ping"));
            await Assert.ThrowsAnyAsync<HttpRequestException>(() => http.GetAsync($"https://127.0.0.1:{lanPort}/ping"));

            // Re-add 127.0.0.1 -> binds cleanly again.
            currentAddresses = ["127.0.0.1"];
            var restored = await lanListener.ReconcileAsync();
            Assert.True(restored.Active);
            Assert.Null(restored.PortProblem);
            Assert.Equal(["127.0.0.1"], restored.BoundHosts);
            Assert.Equal($"https:127.0.0.1:{lanPort}", await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping"));

            await app.StopAsync();
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task KestrelPortConflictRecordsProblemWithoutCrashingAndRecoversWhenPortFrees()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-conflict-");
        TcpListener? blocker = null;
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            var localPort = FreePort(IPAddress.Loopback);
            blocker = new TcpListener(IPAddress.Loopback, 0);
            blocker.Start();
            var lanPort = ((IPEndPoint)blocker.LocalEndpoint).Port;
            while (lanPort == localPort) localPort = FreePort(IPAddress.Loopback);

            string[] currentAddresses = ["127.0.0.1"];
            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => currentAddresses,
                pollInterval: TimeSpan.FromMinutes(10),
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            Assert.False(lanListener.IsActive);
            Assert.Contains(lanListener.Status().PortProblem, new[] { "in-use", "reserved" });

            await using var app = await StartTestAppAsync(localPort, lanListener);
            using var http = CreatePinnedClient(cert, out _);

            // Agent started cleanly on loopback despite LAN port conflict.
            Assert.Equal($"http:127.0.0.1:{localPort}", await http.GetStringAsync($"http://127.0.0.1:{localPort}/ping"));

            // Release the conflicting listener; next reconcile automatically binds and clears portProblem.
            blocker.Stop();
            blocker.Dispose();
            blocker = null;

            var recovered = await lanListener.ReconcileAsync();
            Assert.True(recovered.Active);
            Assert.Null(recovered.PortProblem);
            Assert.Equal(["127.0.0.1"], recovered.BoundHosts);
            Assert.Equal($"https:127.0.0.1:{lanPort}", await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping"));

            await app.StopAsync();
        }
        finally
        {
            blocker?.Dispose();
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task FallbackPollTimerAutomaticallyBindsWhenAddressAppears()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-poll-");
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            var (localPort, lanPort) = ReserveDistinctPorts(IPAddress.Loopback);
            string[] currentAddresses = [];
            var boundSignal = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);

            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => Volatile.Read(ref currentAddresses),
                pollInterval: TimeSpan.FromMilliseconds(100),
                subscribeNetworkEvents: false);
            lanListener.EndpointsChanged += () =>
            {
                if (lanListener.IsActive) boundSignal.TrySetResult();
            };
            lanListener.Initialize();

            await using var app = await StartTestAppAsync(localPort, lanListener);
            using var http = CreatePinnedClient(cert, out _);

            // Flip address source without calling ReconcileAsync manually; the fallback poll timer picks it up.
            Volatile.Write(ref currentAddresses, ["127.0.0.1"]);
            await boundSignal.Task.WaitAsync(TimeSpan.FromSeconds(5));

            Assert.True(lanListener.IsActive);
            Assert.Null(lanListener.Status().PortProblem);
            Assert.Equal(["127.0.0.1"], lanListener.Status().BoundHosts);
            Assert.Equal($"https:127.0.0.1:{lanPort}", await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping"));

            await app.StopAsync();
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task DynamicRebindExcludesWiredEthernetAndNeverBindsWildcard()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-wired-");
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            Lan.AdapterAddressInfo[] adapters =
            [
                new("en0", "Ethernet", NetworkInterfaceType.Ethernet, true, [IPAddress.Parse("192.168.0.10")]),
                new("en5", "USB LAN", NetworkInterfaceType.Ethernet, false, [IPAddress.Parse("192.168.50.10")]),
                new("docker0", "docker0", NetworkInterfaceType.Ethernet, false, [IPAddress.Parse("172.17.0.1")]),
            ];

            using var lanListener = new LanListener(
                8766,
                cert,
                addressSource: () => Lan.Addresses(adapters),
                portProber: (_, _) => null,
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            // Wired Ethernet only -> nothing bound, no-wifi reported, no 0.0.0.0 wildcard.
            Assert.False(lanListener.IsActive);
            Assert.Equal("no-wifi", lanListener.Status().PortProblem);
            Assert.Empty(lanListener.Status().BoundHosts);
            Assert.Empty(lanListener.Configuration.GetSection("Endpoints").GetChildren());

            // Wi-Fi + Tailscale arrive alongside wired Ethernet -> only Wi-Fi and Tailscale are configured.
            adapters =
            [
                new("en0", "Ethernet", NetworkInterfaceType.Ethernet, true, [IPAddress.Parse("192.168.0.10")]),
                new("en1", "Wi-Fi", NetworkInterfaceType.Wireless80211, true, [IPAddress.Parse("192.168.0.167")]),
                new("utun5", "Tailscale Tunnel", NetworkInterfaceType.Unknown, false, [IPAddress.Parse("100.115.54.52")]),
            ];
            var phase2 = await lanListener.ReconcileAsync();
            Assert.True(phase2.Active);
            Assert.Null(phase2.PortProblem);
            Assert.Equal(["192.168.0.167", "100.115.54.52"], phase2.BoundHosts);
            var urls2 = lanListener.Configuration.GetSection("Endpoints").GetChildren().Select(c => c["Url"] ?? "").ToArray();
            Assert.Equal(["https://100.115.54.52:8766", "https://192.168.0.167:8766"], urls2.OrderBy(u => u).ToArray());
            Assert.DoesNotContain(urls2, u => u.Contains("192.168.0.10") || u.Contains("0.0.0.0"));

            // Wi-Fi DHCP IP changes and WireGuard arrives; wired Ethernet remains excluded.
            adapters =
            [
                new("en0", "Ethernet", NetworkInterfaceType.Ethernet, true, [IPAddress.Parse("192.168.0.10")]),
                new("en1", "Wi-Fi", NetworkInterfaceType.Wireless80211, true, [IPAddress.Parse("192.168.1.44")]),
                new("utun5", "Tailscale Tunnel", NetworkInterfaceType.Unknown, false, [IPAddress.Parse("100.115.54.52")]),
                new("wg0", "WireGuard Tunnel", NetworkInterfaceType.Tunnel, false, [IPAddress.Parse("172.29.82.15")]),
            ];
            var phase3 = await lanListener.ReconcileAsync();
            Assert.True(phase3.Active);
            Assert.Null(phase3.PortProblem);
            Assert.Equal(["192.168.1.44", "100.115.54.52", "172.29.82.15"], phase3.BoundHosts);
            Assert.False(Lan.HasUnboundAddresses(phase3.BoundHosts, Lan.Addresses(adapters)));
            var urls3 = lanListener.Configuration.GetSection("Endpoints").GetChildren().Select(c => c["Url"] ?? "").ToArray();
            Assert.DoesNotContain(urls3, u => u.Contains("192.168.0.10") || u.Contains("192.168.0.167") || u.Contains("0.0.0.0"));
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task PartialPortConflictBindsFreeHostAndRecordsProblemForConflictingHost()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-partial-");
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            string[] hosts = ["192.168.0.167", "100.115.54.52"];
            using var lanListener = new LanListener(
                8766,
                cert,
                addressSource: () => hosts,
                portProber: (_, ip) => ip.Equals(IPAddress.Parse("192.168.0.167")) ? "in-use" : null,
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            var status = lanListener.Status();
            Assert.True(status.Active);
            Assert.Equal(["100.115.54.52"], status.BoundHosts);
            Assert.Equal("in-use", status.PortProblem);

            // Reconcile preserves the already-bound host without re-probing it.
            var after = await lanListener.ReconcileAsync();
            Assert.True(after.Active);
            Assert.Equal(["100.115.54.52"], after.BoundHosts);
            Assert.Equal("in-use", after.PortProblem);
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task KestrelSurvivesToctouBindFailureOnReloadAndRecoversOnNextReconcile()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-toctou-");
        TcpListener? blocker = null;
        try
        {
            using var cert = Lan.Certificate(dir.FullName);
            var localPort = FreePort(IPAddress.Loopback);
            blocker = new TcpListener(IPAddress.Loopback, 0);
            blocker.Start();
            var lanPort = ((IPEndPoint)blocker.LocalEndpoint).Port;
            while (lanPort == localPort) localPort = FreePort(IPAddress.Loopback);

            string[] currentAddresses = [];
            var skipFirstProbe = true;
            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => currentAddresses,
                portProber: (p, ip) =>
                {
                    if (skipFirstProbe)
                    {
                        skipFirstProbe = false;
                        return null; // Simulate port grabbed between probe and Kestrel BindAsync
                    }
                    return Lan.PortProblem(p, ip);
                },
                pollInterval: TimeSpan.FromMinutes(10),
                reloadSettleTimeout: TimeSpan.FromMilliseconds(400),
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            await using var app = await StartTestAppAsync(localPort, lanListener);
            using var http = CreatePinnedClient(cert, out _);

            // Attempt dynamic bind while blocker holds the port and initial probe lied.
            currentAddresses = ["127.0.0.1"];
            var failed = await lanListener.ReconcileAsync();
            Assert.False(failed.Active);
            Assert.Empty(failed.BoundHosts);
            Assert.Contains(failed.PortProblem, new[] { "in-use", "reserved", "failed" });
            // Kestrel did not crash: loopback settings listener still serves requests.
            Assert.Equal($"http:127.0.0.1:{localPort}", await http.GetStringAsync($"http://127.0.0.1:{localPort}/ping"));

            // Once the blocker exits, a subsequent reconcile binds cleanly because the failed endpoint was pruned.
            blocker.Stop();
            blocker.Dispose();
            blocker = null;

            var recovered = await lanListener.ReconcileAsync();
            Assert.True(recovered.Active);
            Assert.Null(recovered.PortProblem);
            Assert.Equal(["127.0.0.1"], recovered.BoundHosts);
            Assert.Equal($"https:127.0.0.1:{lanPort}", await http.GetStringAsync($"https://127.0.0.1:{lanPort}/ping"));

            await app.StopAsync();
        }
        finally
        {
            blocker?.Dispose();
            dir.Delete(recursive: true);
        }
    }

    [Fact]
    public async Task RequestGateAuthorizesRequestsImmediatelyAfterDynamicBindFromNoWifi()
    {
        var dir = Directory.CreateTempSubdirectory("phonebox-dynlan-gate-");
        try
        {
            var cfgPath = Path.Combine(dir.FullName, "config.json");
            var cfg = new ConfigStore(cfgPath);
            var (localPort, lanPort) = ReserveDistinctPorts(IPAddress.Loopback);
            Assert.Null(cfg.Save($$$"""{"lan":{"enabled":true,"port":{{{lanPort}}},"token":"phone-secret-token","webhookToken":"hook-secret-token"}}"""));
            using var cert = Lan.Certificate(dir.FullName);

            string[] currentAddresses = [];
            using var lanListener = new LanListener(
                lanPort,
                cert,
                addressSource: () => currentAddresses,
                pollInterval: TimeSpan.FromMinutes(10),
                subscribeNetworkEvents: false);
            lanListener.Initialize();

            var builder = WebApplication.CreateBuilder();
            builder.Logging.ClearProviders();
            builder.WebHost.ConfigureKestrel(k =>
            {
                k.Listen(IPAddress.Loopback, localPort);
                lanListener.ConfigureKestrel(k);
            });
            lanListener.Register(builder.Services);
            await using var app = builder.Build();
            var gate = new RequestGate(localPort, [$"http://127.0.0.1:{localPort}"], null, lanPort, cfg, _ => false, Microsoft.Extensions.Logging.Abstractions.NullLogger.Instance);
            app.UseRouting();
            app.Use(gate.InvokeAsync);
            app.MapGet("/api/state", () => Results.Text("ok-state"));
            app.MapGet("/api/settings", () => Results.Text("ok-settings"));
            await app.StartAsync();

            using var http = CreatePinnedClient(cert, out _);
            // Local settings works before Wi-Fi connects.
            Assert.Equal("ok-settings", await http.GetStringAsync($"http://127.0.0.1:{localPort}/api/settings"));

            // Wi-Fi connects after startup -> dynamically bound LAN port works through RequestGate.
            currentAddresses = ["127.0.0.1"];
            var status = await lanListener.ReconcileAsync();
            Assert.True(status.Active);

            using var authed = new HttpRequestMessage(HttpMethod.Get, $"https://127.0.0.1:{lanPort}/api/state");
            authed.Headers.Add("Authorization", "Bearer phone-secret-token");
            authed.Headers.Add("X-PhoneBox-Device", "a1b2c3d4e5f6a1b2");
            using var okRes = await http.SendAsync(authed);
            Assert.Equal(HttpStatusCode.OK, okRes.StatusCode);
            Assert.Equal("ok-state", await okRes.Content.ReadAsStringAsync());

            // Unauthenticated or local-only path over LAN HTTPS is still rejected.
            using var denied = new HttpRequestMessage(HttpMethod.Get, $"https://127.0.0.1:{lanPort}/api/settings");
            denied.Headers.Add("Authorization", "Bearer phone-secret-token");
            denied.Headers.Add("X-PhoneBox-Device", "a1b2c3d4e5f6a1b2");
            using var deniedRes = await http.SendAsync(denied);
            Assert.Equal(HttpStatusCode.Forbidden, deniedRes.StatusCode);

            await app.StopAsync();
        }
        finally
        {
            dir.Delete(recursive: true);
        }
    }

    [Theory]
    // Started disabled -> restart only if user enabled it.
    [InlineData(false, 8766, false, 8766, false, null, "", "", false)]
    [InlineData(false, 8766, true, 8766, false, null, "", "192.168.0.50", true)]
    // Started enabled, active, all bound -> no restart needed.
    [InlineData(true, 8766, true, 8766, true, null, "192.168.0.50", "192.168.0.50", false)]
    // Started enabled, no-wifi -> no restart needed (binds automatically when Wi-Fi/VPN connects).
    [InlineData(true, 8766, true, 8766, false, "no-wifi", "", "", false)]
    // Started enabled, port conflict on same port -> no restart needed unless port changes.
    [InlineData(true, 8766, true, 8766, false, "in-use", "", "192.168.0.50", false)]
    [InlineData(true, 8766, true, 8770, false, "in-use", "", "192.168.0.50", true)]
    // Started enabled, user changed port -> restart needed.
    [InlineData(true, 8766, true, 8770, true, null, "192.168.0.50", "192.168.0.50", true)]
    // Started enabled, user turned LAN off -> restart needed only if currently bound.
    [InlineData(true, 8766, false, 8766, true, null, "192.168.0.50", "192.168.0.50", true)]
    [InlineData(true, 8766, false, 8766, false, "no-wifi", "", "", false)]
    // Unbound address while no portProblem recorded -> true until rebound.
    [InlineData(true, 8766, true, 8766, true, null, "192.168.0.50", "192.168.0.50,100.115.54.52", true)]
    public void ComputeRestartNeededCoversAllStates(
        bool startedEnabled,
        int startedPort,
        bool configuredEnabled,
        int configuredPort,
        bool active,
        string? portProblem,
        string boundCsv,
        string currentCsv,
        bool expected)
    {
        var bound = boundCsv.Split(',', StringSplitOptions.RemoveEmptyEntries);
        var current = currentCsv.Split(',', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(expected, LanListener.ComputeRestartNeeded(
            startedEnabled, startedPort, configuredEnabled, configuredPort,
            active, portProblem, bound, current));
    }
}
