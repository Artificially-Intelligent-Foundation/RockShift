// When another program holds the service port, the service exits with PORT_IN_USE (src/http.js). The app then keeps
// working without asking the user anything: it picks the next free port, remembers it (app-settings.json
// StoredServicePort, read by AppPrefs.ServicePort) and reopens itself, so every page, the command bar and every
// client use the new port. Same behaviour as macOS (app/Sources/OpenSkydive/ServicePort.swift).
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;

namespace OpenSkydive.Win.Shell;

public sealed partial class ServiceSupervisor
{
    /// <summary>Exit status of a service whose port another program holds (src/http.js PORT_IN_USE).</summary>
    public const int PortInUse = 98;

    /// <summary>Raised after the port moved: the shell reopens the app so everything is built with the new port.</summary>
    public event Action? PortMoved;

    /// <summary>
    /// Moves the service to a free port and asks the shell to reopen the app. False when the port is pinned by
    /// OPENSKYDIVE_PORT (a developer's choice), no free port is found or nobody reopens the app, so the usual
    /// restart back-off applies.
    /// </summary>
    private bool MoveToFreePort()
    {
        if (!string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("OPENSKYDIVE_PORT")) || PortMoved == null) return false;
        if (FreePort(after: Port) is not { } free) return false;
        AppPrefs.Shared.StoredServicePort = free;
        AppPrefs.Shared.Save();
        AppendLog(Path.Combine(AppPrefs.StateDir, "service-host.log"),
            $"[{DateTime.Now:O}] port {Port} is held by another program; moving the service to {free}");
        PortMoved.Invoke();
        return true;
    }

    /// <summary>The first port after <paramref name="port"/> (up to <paramref name="span"/> further) free at 127.0.0.1.</summary>
    public static int? FreePort(int after, int span = 100)
    {
        var start = after < 18790 || after > 65_000 ? 18790 : after;
        for (var p = start + 1; p <= start + span; p++)
            if (IsFree(p)) return p;
        return null;
    }

    /// <summary>Whether 127.0.0.1:<paramref name="port"/> can be bound right now (also false inside an excluded range).</summary>
    public static bool IsFree(int port)
    {
        try
        {
            var probe = new TcpListener(IPAddress.Loopback, port) { ExclusiveAddressUse = true };
            probe.Start();
            probe.Stop();
            return true;
        }
        catch (SocketException)
        {
            return false;
        }
    }

    /// <summary>Starts a detached helper that opens this app again once the current process has quit.</summary>
    public static void ScheduleRelaunch()
    {
        var exe = Environment.ProcessPath;
        if (string.IsNullOrEmpty(exe)) return;
        // A side-by-side test instance (--allow-multiple) must come back as one, or it forwards to the other and quits.
        var extra = Environment.GetCommandLineArgs().Contains("--allow-multiple", StringComparer.OrdinalIgnoreCase) ? " --allow-multiple" : "";
        // ping waits about two seconds without a console window; the single-instance lock is free by then.
        Process.Start(new ProcessStartInfo
        {
            FileName = Path.Combine(Environment.SystemDirectory, "cmd.exe"),
            Arguments = $"/d /c ping -n 3 127.0.0.1 >nul & start \"\" \"{exe}\"{extra}",
            CreateNoWindow = true,
            UseShellExecute = false,
            WorkingDirectory = Path.GetDirectoryName(exe) ?? AppContext.BaseDirectory
        });
    }
}
