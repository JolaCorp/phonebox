using System.Collections.Concurrent;
using System.ComponentModel;
using System.Diagnostics;
using System.IO.Pipes;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

namespace PhoneBox.Agent;

/// <summary>
/// Spawns macOS child processes with <c>posix_spawn</c> + <c>POSIX_SPAWN_CLOEXEC_DEFAULT</c> and reaps them via a
/// single <c>kqueue</c> (<c>EVFILT_PROC</c>) watcher, avoiding .NET's multi-threaded <c>fork()</c> deadlock on macOS.
/// </summary>
internal static class MacSpawn
{
    private const string Native = "PhoneBoxMacSpawn";
    private const int SigKill = 9;
    private const int MaxPathBytes = 4096;

    [DllImport(Native, EntryPoint = "phonebox_mac_spawn")]
    private static extern int NativeSpawn(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string path,
        nint[] argv,
        nint[]? envp,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string? cwd,
        int redirectStdin,
        out int pid,
        out int stdinFd,
        out int stdoutFd,
        out int stderrFd);

    [DllImport(Native, EntryPoint = "phonebox_mac_kq_create", SetLastError = true)]
    private static extern int NativeKqCreate();

    [DllImport(Native, EntryPoint = "phonebox_mac_kq_watch")]
    private static extern int NativeKqWatch(int kq, int pid);

    [DllImport(Native, EntryPoint = "phonebox_mac_kq_wait")]
    private static extern int NativeKqWait(int kq, out int pid, out int exitCode);

    [DllImport(Native, EntryPoint = "phonebox_mac_reap")]
    private static extern int NativeReap(int pid, int waitBlock, out int exitCode);

    [DllImport(Native, EntryPoint = "phonebox_mac_kill_group")]
    private static extern void NativeKillGroup(int pid, int sig);

    [DllImport(Native, EntryPoint = "phonebox_mac_kill_pid")]
    private static extern int NativeKillPid(int pid, int sig);

    [DllImport(Native, EntryPoint = "phonebox_mac_pid_info")]
    private static extern int NativePidInfo(int pid, out int ppid, byte[] pathBuf, int pathBufLen);

    [DllImport("libc", EntryPoint = "access")]
    private static extern int NativeAccess([MarshalAs(UnmanagedType.LPUTF8Str)] string path, int mode);

    internal sealed class ChildWaiter
    {
        public readonly object ReapLock = new();
        public bool Reaped;
        public readonly TaskCompletionSource<int> Tcs = new(TaskCreationOptions.RunContinuationsAsynchronously);
    }

    private static readonly object ReaperLock = new();
    private static readonly ConcurrentDictionary<int, ChildWaiter> Waiters = new();
    private static int _kq = -1;
    private static Thread? _reaperThread;

    private static int EnsureReaper()
    {
        var existing = Volatile.Read(ref _kq);
        if (existing >= 0) return existing;
        lock (ReaperLock)
        {
            if (_kq >= 0) return _kq;
            var kq = NativeKqCreate();
            if (kq < 0)
            {
                var err = Marshal.GetLastPInvokeError();
                throw new Win32Exception(err != 0 ? err : 12, "Could not create kqueue for MacSpawn.");
            }
            _kq = kq;
            _reaperThread = new Thread(ReaperLoop)
            {
                Name = "MacSpawnReaper",
                IsBackground = true,
            };
            _reaperThread.Start(kq);
            return kq;
        }
    }

    private static void ReaperLoop(object? state)
    {
        var kq = (int)state!;
        while (true)
        {
            var status = NativeKqWait(kq, out var pid, out var kqCode);
            if (status <= 0) break;
            if (!Waiters.TryGetValue(pid, out var waiter)) continue;

            int finalCode;
            lock (waiter.ReapLock)
            {
                waiter.Reaped = true;
                var reapOk = NativeReap(pid, waitBlock: 1, out var reapedCode);
                finalCode = reapOk == 1 ? reapedCode : kqCode;
            }
            Waiters.TryRemove(pid, out _);
            waiter.Tcs.TrySetResult(finalCode);
        }
    }

    internal sealed class MacSpawnProcess : IDisposable
    {
        private readonly ChildWaiter _waiter;
        private int _disposed;

        internal MacSpawnProcess(
            int pid,
            ChildWaiter waiter,
            StreamWriter? standardInput,
            StreamReader standardOutput,
            StreamReader standardError)
        {
            Pid = pid;
            _waiter = waiter;
            StandardInput = standardInput;
            StandardOutput = standardOutput;
            StandardError = standardError;
        }

        public int Pid { get; }
        public StreamWriter? StandardInput { get; }
        public StreamReader StandardOutput { get; }
        public StreamReader StandardError { get; }
        public Task<int> ExitTask => _waiter.Tcs.Task;

        public void KillTree()
        {
            lock (_waiter.ReapLock)
            {
                if (_waiter.Reaped) return;
                NativeKillGroup(Pid, SigKill);
            }
        }

        public void Dispose()
        {
            if (Interlocked.Exchange(ref _disposed, 1) != 0) return;
            CloseQuietly(StandardInput);
            CloseQuietly(StandardOutput);
            CloseQuietly(StandardError);
        }

        private static void CloseQuietly(IDisposable? stream)
        {
            if (stream is null) return;
            try { stream.Dispose(); }
            catch (Exception ex) when (ex is IOException or ObjectDisposedException) { }
        }
    }

    /// <summary>
    /// Splits a single-string <see cref="ProcessStartInfo.Arguments"/> value using .NET's Unix
    /// <c>Process.ParseArgumentsIntoList</c> rules (whitespace separation, double quotes, and backslash escapes).
    /// </summary>
    internal static IReadOnlyList<string> SplitArguments(string arguments)
    {
        var results = new List<string>();
        if (string.IsNullOrEmpty(arguments)) return results;

        var current = new StringBuilder();
        var i = 0;
        var length = arguments.Length;

        while (i < length)
        {
            while (i < length && char.IsWhiteSpace(arguments[i])) i++;
            if (i >= length) break;

            current.Clear();
            var inQuotes = false;

            while (i < length)
            {
                var c = arguments[i];
                if (c == '\\')
                {
                    var backslashes = 0;
                    while (i < length && arguments[i] == '\\')
                    {
                        backslashes++;
                        i++;
                    }
                    if (i < length && arguments[i] == '"')
                    {
                        current.Append('\\', backslashes / 2);
                        if ((backslashes & 1) != 0)
                        {
                            current.Append('"');
                            i++;
                        }
                    }
                    else
                    {
                        current.Append('\\', backslashes);
                    }
                }
                else if (c == '"')
                {
                    inQuotes = !inQuotes;
                    i++;
                }
                else if (!inQuotes && char.IsWhiteSpace(c))
                {
                    break;
                }
                else
                {
                    current.Append(c);
                    i++;
                }
            }

            results.Add(current.ToString());
        }

        return results;
    }

    internal static string ResolveExecutable(string fileName, IDictionary<string, string?> env)
    {
        if (string.IsNullOrEmpty(fileName) || fileName.Contains('/')) return fileName;

        var pathValue = env.TryGetValue("PATH", out var envPath) && !string.IsNullOrEmpty(envPath)
            ? envPath
            : Environment.GetEnvironmentVariable("PATH");

        var searchDirs = (pathValue ?? "")
            .Split(':', StringSplitOptions.RemoveEmptyEntries)
            .Concat(["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin", "/usr/sbin", "/sbin"]);

        foreach (var rawDir in searchDirs)
        {
            var dir = rawDir.Trim('"', ' ');
            if (string.IsNullOrEmpty(dir)) continue;
            var candidate = Path.Combine(dir, fileName);
            if (!Directory.Exists(candidate) && File.Exists(candidate) && NativeAccess(candidate, 1 /* X_OK */) == 0)
                return candidate;
        }

        return fileName;
    }

    internal static MacSpawnProcess Start(ProcessStartInfo start, bool redirectStdin)
    {
        var kq = EnsureReaper();
        var env = start.Environment;
        var resolvedPath = ResolveExecutable(start.FileName, env);

        var argList = start.ArgumentList.Count > 0
            ? start.ArgumentList
            : SplitArguments(start.Arguments);

        var argvStrings = new string[1 + argList.Count];
        argvStrings[0] = start.FileName;
        for (var i = 0; i < argList.Count; i++)
            argvStrings[i + 1] = argList[i];

        var envStrings = new List<string>(env.Count);
        foreach (var kv in env)
        {
            if (kv.Key is not null && kv.Value is not null)
                envStrings.Add($"{kv.Key}={kv.Value}");
        }

        var argvPtrs = new nint[argvStrings.Length + 1];
        var envpPtrs = new nint[envStrings.Count + 1];
        var allocs = new List<nint>(argvStrings.Length + envStrings.Count);

        var cwd = string.IsNullOrEmpty(start.WorkingDirectory) ? null : start.WorkingDirectory;
        int rc;
        int pid;
        int stdinFd;
        int stdoutFd;
        int stderrFd;

        try
        {
            for (var i = 0; i < argvStrings.Length; i++)
            {
                var ptr = Marshal.StringToCoTaskMemUTF8(argvStrings[i]);
                allocs.Add(ptr);
                argvPtrs[i] = ptr;
            }
            for (var i = 0; i < envStrings.Count; i++)
            {
                var ptr = Marshal.StringToCoTaskMemUTF8(envStrings[i]);
                allocs.Add(ptr);
                envpPtrs[i] = ptr;
            }

            rc = NativeSpawn(
                resolvedPath,
                argvPtrs,
                envpPtrs,
                cwd,
                redirectStdin ? 1 : 0,
                out pid,
                out stdinFd,
                out stdoutFd,
                out stderrFd);
        }
        finally
        {
            foreach (var ptr in allocs)
                Marshal.ZeroFreeCoTaskMemUTF8(ptr);
        }

        if (rc != 0)
            throw new Win32Exception(rc, $"Could not start {start.FileName} (errno {rc})");

        var waiter = new ChildWaiter();
        Waiters[pid] = waiter;
        var watchRc = NativeKqWatch(kq, pid);
        if (watchRc != 0)
        {
            int code;
            lock (waiter.ReapLock)
            {
                waiter.Reaped = true;
                var reapOk = NativeReap(pid, waitBlock: 1, out var reapedCode);
                code = reapOk == 1 ? reapedCode : -1;
            }
            Waiters.TryRemove(pid, out _);
            waiter.Tcs.TrySetResult(code);
        }

        var utf8NoBom = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false);
        StreamWriter? stdinWriter = null;
        StreamReader? stdoutReader = null;
        StreamReader? stderrReader = null;
        try
        {
            if (redirectStdin)
            {
                var inHandle = new SafePipeHandle((nint)stdinFd, ownsHandle: true);
                var inStream = new AnonymousPipeClientStream(PipeDirection.Out, inHandle);
                stdinWriter = new StreamWriter(inStream, utf8NoBom);
            }

            var outHandle = new SafePipeHandle((nint)stdoutFd, ownsHandle: true);
            var outStream = new AnonymousPipeClientStream(PipeDirection.In, outHandle);
            stdoutReader = new StreamReader(outStream, utf8NoBom);

            var errHandle = new SafePipeHandle((nint)stderrFd, ownsHandle: true);
            var errStream = new AnonymousPipeClientStream(PipeDirection.In, errHandle);
            stderrReader = new StreamReader(errStream, utf8NoBom);

            return new MacSpawnProcess(pid, waiter, stdinWriter, stdoutReader, stderrReader);
        }
        catch
        {
            stdinWriter?.Dispose();
            stdoutReader?.Dispose();
            stderrReader?.Dispose();
            throw;
        }
    }

    internal static async Task<ToolProcess.Result> RunAsync(ProcessStartInfo start, TimeSpan timeout, CancellationToken ct, string? stdin)
    {
        ct.ThrowIfCancellationRequested();
        start.WorkingDirectory = string.IsNullOrEmpty(start.WorkingDirectory) ? AppPaths.NeutralCwd : start.WorkingDirectory;

        using var proc = Start(start, redirectStdin: stdin is not null);
        using var deadline = CancellationTokenSource.CreateLinkedTokenSource(ct);
        deadline.CancelAfter(timeout);
        using var cancelKill = deadline.Token.Register(static state => ((MacSpawnProcess)state!).KillTree(), proc);

        var outTask = proc.StandardOutput.ReadToEndAsync(deadline.Token);
        var errTask = proc.StandardError.ReadToEndAsync(deadline.Token);

        try
        {
            if (stdin is not null)
            {
                try
                {
                    await proc.StandardInput!.WriteAsync(stdin.AsMemory(), deadline.Token);
                    await proc.StandardInput.FlushAsync(deadline.Token);
                    proc.StandardInput.Dispose();
                }
                catch (Exception ex) when (ex is IOException or ObjectDisposedException) { }
                deadline.Token.ThrowIfCancellationRequested();
            }

            var exitCode = await proc.ExitTask.WaitAsync(deadline.Token);
            await Task.WhenAll(outTask, errTask).WaitAsync(deadline.Token);
            return new ToolProcess.Result(exitCode, await outTask, await errTask);
        }
        catch (OperationCanceledException)
        {
            proc.KillTree();
            try { await proc.ExitTask.WaitAsync(TimeSpan.FromSeconds(5)); }
            catch (TimeoutException) { }
            try { await Task.WhenAll(outTask, errTask).WaitAsync(TimeSpan.FromSeconds(5)); }
            catch (Exception ex) when (ex is OperationCanceledException or TimeoutException or IOException or ObjectDisposedException) { }
            ct.ThrowIfCancellationRequested();
            throw new TimeoutException(Path.GetFileName(start.FileName) + " timed out");
        }
    }

    internal static (int ParentPid, string? ExecutablePath)? GetProcessInfo(int pid)
    {
        if (pid <= 0) return null;
        var pathBuf = new byte[MaxPathBytes];
        if (NativePidInfo(pid, out var ppid, pathBuf, pathBuf.Length) == 0) return null;
        var len = Array.IndexOf(pathBuf, (byte)0);
        if (len < 0) len = pathBuf.Length;
        var exePath = len > 0 ? Encoding.UTF8.GetString(pathBuf, 0, len) : null;
        return (ppid, exePath);
    }

    internal static bool KillPid(int pid, int sig = SigKill) =>
        pid > 0 && NativeKillPid(pid, sig) == 0;
}
