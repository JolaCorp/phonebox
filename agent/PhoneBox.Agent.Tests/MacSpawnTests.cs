using System.ComponentModel;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using PhoneBox.Agent;
using Xunit;

[Collection("Process deadline")]
public sealed class MacSpawnTests
{
    [Fact]
    public async Task SpawnedChildDoesNotInheritListeningSocket()
    {
        if (!OperatingSystem.IsMacOS()) return;

        using var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        var port = ((IPEndPoint)listener.LocalEndpoint).Port;

        var psi = new ProcessStartInfo("/bin/sh");
        psi.ArgumentList.Add("-c");
        psi.ArgumentList.Add("/usr/sbin/lsof -nP -a -p $$ -iTCP -sTCP:LISTEN || true");

        var result = await ToolProcess.RunAsync(psi, TimeSpan.FromSeconds(10), CancellationToken.None);
        Assert.Equal(0, result.ExitCode);
        Assert.DoesNotContain($":{port}", result.Output, StringComparison.Ordinal);
    }

    [Fact]
    public async Task TimeoutReapsEntireProcessGroupIncludingGrandchild()
    {
        if (!OperatingSystem.IsMacOS()) return;

        var marker = Path.Combine(Path.GetTempPath(), "pb-macspawn-gc-" + Guid.NewGuid());
        int grandchildPid = 0;
        try
        {
            var psi = new ProcessStartInfo("/bin/sh");
            psi.ArgumentList.Add("-c");
            psi.ArgumentList.Add($"sleep 60 & echo $! > '{marker}'; wait");

            await Assert.ThrowsAsync<TimeoutException>(() =>
                ToolProcess.RunAsync(psi, TimeSpan.FromMilliseconds(1500), CancellationToken.None));

            Assert.True(File.Exists(marker), "Grandchild marker file was not written before timeout.");
            grandchildPid = int.Parse((await File.ReadAllTextAsync(marker)).Trim());

            var dead = false;
            for (var attempt = 0; attempt < 20; attempt++)
            {
                if (!IsAlive(grandchildPid))
                {
                    dead = true;
                    break;
                }
                await Task.Delay(50);
            }
            Assert.True(dead, $"Grandchild PID {grandchildPid} survived process-group timeout reap.");
        }
        finally
        {
            if (grandchildPid > 0 && IsAlive(grandchildPid))
            {
                try { using var p = Process.GetProcessById(grandchildPid); p.Kill(entireProcessTree: true); }
                catch (ArgumentException) { }
            }
            try { File.Delete(marker); } catch (IOException) { }
        }

        static bool IsAlive(int pid)
        {
            try { using var p = Process.GetProcessById(pid); return !p.HasExited; }
            catch (ArgumentException) { return false; }
        }
    }

    [Fact]
    public async Task HonorsCustomWorkingDirectoryAndEnvironment()
    {
        if (!OperatingSystem.IsMacOS()) return;

        var tempDir = Directory.CreateTempSubdirectory("pb-macspawn-cwd-");
        try
        {
            var psi = new ProcessStartInfo("/bin/sh")
            {
                WorkingDirectory = tempDir.FullName,
            };
            psi.ArgumentList.Add("-c");
            psi.ArgumentList.Add("pwd; printf \"%s\" \"$PB_TEST_ENV\"");
            psi.Environment["PB_TEST_ENV"] = "hello-spawn";

            var result = await MacSpawn.RunAsync(psi, TimeSpan.FromSeconds(10), CancellationToken.None, stdin: null);
            Assert.Equal(0, result.ExitCode);
            var lines = result.Output.Split('\n');
            Assert.Equal(2, lines.Length);
            Assert.True(UpdateService.SameFolder(lines[0], tempDir.FullName),
                $"Expected cwd '{tempDir.FullName}', got '{lines[0]}'.");
            Assert.Equal("hello-spawn", lines[1]);
        }
        finally
        {
            try { tempDir.Delete(recursive: true); } catch (IOException) { }
        }
    }

    [Fact]
    public async Task MissingExecutableThrowsWin32Exception()
    {
        if (!OperatingSystem.IsMacOS()) return;

        var psi = new ProcessStartInfo("/nonexistent/phonebox-missing-binary-" + Guid.NewGuid());
        await Assert.ThrowsAsync<Win32Exception>(() =>
            ToolProcess.RunAsync(psi, TimeSpan.FromSeconds(5), CancellationToken.None));
    }

    [Fact]
    public async Task ConcurrentSpawnsSucceedWithoutDeadlockOrLeaks()
    {
        if (!OperatingSystem.IsMacOS()) return;

        var tasks = Enumerable.Range(0, 40).Select(async i =>
        {
            var psi = new ProcessStartInfo("/bin/sh");
            psi.ArgumentList.Add("-c");
            psi.ArgumentList.Add($"printf 'item-{i}'");
            var res = await ToolProcess.RunAsync(psi, TimeSpan.FromSeconds(15), CancellationToken.None);
            Assert.Equal(0, res.ExitCode);
            Assert.Equal($"item-{i}", res.Output);
        });

        await Task.WhenAll(tasks);
    }

    [Fact]
    public void SplitArgumentsHandlesQuotesAndEscapes()
    {
        Assert.Equal([], MacSpawn.SplitArguments(""));
        Assert.Equal(["one", "two", "three"], MacSpawn.SplitArguments("  one\ttwo  three  "));
        Assert.Equal(["hello world", "next"], MacSpawn.SplitArguments("\"hello world\" next"));
        Assert.Equal(["a\"b", "c\\d", "e\\"], MacSpawn.SplitArguments("\"a\\\"b\" c\\d \"e\\\\\""));
        Assert.Equal(["first", "", "third"], MacSpawn.SplitArguments("first \"\" third"));
    }
}
