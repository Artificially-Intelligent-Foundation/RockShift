using System.Runtime.InteropServices;
using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.UI.Composition;
using Microsoft.UI.Composition;
using Microsoft.UI.Dispatching;
using Windows.Foundation;
using Windows.Graphics.Capture;
using WinRT;
using WinDX = Windows.Graphics.DirectX;

namespace OpenSkydive.CommandBar;

/// <summary>
/// The live desktop behind the command bar's windows: one Windows.Graphics.Capture session per monitor that has a
/// visible subscriber, each subscriber window excluded from capture (WDA_EXCLUDEFROMCAPTURE) so it never sees
/// itself, and each frame's piece under a window's client rect drawn into that window's surface. A session stops
/// within a second of its last subscriber hiding.
/// </summary>
static class DesktopFeed
{
    [ComImport, Guid("3628E81B-3CAC-4C60-B7F4-23CE0E0C3356"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IGraphicsCaptureItemInterop
    {
        nint CreateForWindow(nint window, in Guid iid);
        nint CreateForMonitor(nint monitor, in Guid iid);
    }

    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT Monitor, Work; public uint Flags; }
    [DllImport("user32.dll")] static extern nint MonitorFromWindow(nint hwnd, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(nint hmon, ref MONITORINFO mi);
    [DllImport("user32.dll", SetLastError = true)] static extern bool SetWindowDisplayAffinity(nint hwnd, uint affinity);
    [DllImport("user32.dll")] static extern bool GetWindowDisplayAffinity(nint hwnd, out uint affinity);
    [DllImport("user32.dll")] static extern bool ClientToScreen(nint hwnd, ref POINT p);
    [DllImport("user32.dll")] static extern bool GetClientRect(nint hwnd, out RECT r);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(nint hwnd);

    public sealed class Target(nint hwnd, CompositionDrawingSurface surface)
    {
        public readonly nint Hwnd = hwnd;
        public readonly CompositionDrawingSurface Surface = surface;
        public int Frames;
        public bool Frozen;
        public long FirstTick;
        /// <summary>When the exclusion was last set on a shown window (0: not yet); frames before it settles are dropped.</summary>
        public long ExcludedTick;
    }

    sealed class Session(nint monitor, (int X, int Y) origin, Direct3D11CaptureFramePool pool, GraphicsCaptureSession capture)
    {
        public readonly nint Monitor = monitor;
        public readonly (int X, int Y) Origin = origin;
        public readonly Direct3D11CaptureFramePool Pool = pool;
        public readonly GraphicsCaptureSession Capture = capture;
    }

    static readonly object gate = new();
    static readonly List<Target> targets = [];
    static readonly Dictionary<nint, Session> sessions = [];
    static CanvasDevice? device;
    static DispatcherQueueTimer? timer;

    /// <summary>
    /// Parity and promo captures (<c>OPENSKYDIVE_GLASS_CAPTURE=1</c>): an excluded window is invisible to every
    /// screenshot API, so after a few frames each window keeps its backdrop still and becomes capturable again.
    /// </summary>
    static readonly bool captureMode = Environment.GetEnvironmentVariable("OPENSKYDIVE_GLASS_CAPTURE") == "1";

    /// <summary>A surface the desktop under <paramref name="hwnd"/> is drawn into while the window is visible.</summary>
    public static Target Subscribe(nint hwnd, Compositor compositor, DispatcherQueue queue)
    {
        device ??= CanvasDevice.GetSharedDevice();
        var graphics = CanvasComposition.CreateCompositionGraphicsDevice(compositor, device);
        var surface = graphics.CreateDrawingSurface(new Size(1, 1),
            Microsoft.Graphics.DirectX.DirectXPixelFormat.B8G8R8A8UIntNormalized, Microsoft.Graphics.DirectX.DirectXAlphaMode.Premultiplied);
        SetWindowDisplayAffinity(hwnd, 0x11);
        var target = new Target(hwnd, surface);
        lock (gate) targets.Add(target);
        if (timer is null)
        {
            timer = queue.CreateTimer();
            timer.Interval = TimeSpan.FromMilliseconds(250);
            timer.Tick += (_, _) => Reconcile();
            timer.Start();
        }
        Reconcile();
        return target;
    }

    /// <summary>Starts a session for each monitor with a visible subscriber and stops the others.</summary>
    public static void Reconcile()
    {
        lock (gate)
        {
            var wanted = targets.Where(t => IsWindowVisible(t.Hwnd)).Select(t => MonitorFromWindow(t.Hwnd, 2)).ToHashSet();
            // On the window's own thread: the affinity set before the window first showed does not always hold.
            // A still screen sends no frames, so the capture-mode hold is also checked here.
            foreach (var t in targets.Where(t => captureMode && !t.Frozen && t.Frames > 0 && Environment.TickCount64 - t.FirstTick > 1500))
            {
                t.Frozen = true;
                SetWindowDisplayAffinity(t.Hwnd, 0);
            }
            // An exclusion set before the window first showed reads back as set but DWM does not honour it (the bar
            // showed up inside its own glass): set it again once the window is visible, and after any hide.
            foreach (var t in targets.Where(t => !t.Frozen))
            {
                if (!IsWindowVisible(t.Hwnd)) { t.ExcludedTick = 0; continue; }
                if (t.ExcludedTick != 0) continue;
                SetWindowDisplayAffinity(t.Hwnd, 0);
                var ok = SetWindowDisplayAffinity(t.Hwnd, 0x11);
                t.ExcludedTick = Environment.TickCount64;
                LiquidGlass.Trace($"exclude from capture: {ok} err={Marshal.GetLastWin32Error()}");
            }
            foreach (var mon in sessions.Keys.Where(m => !wanted.Contains(m)).ToList())
            {
                sessions[mon].Capture.Dispose();
                sessions[mon].Pool.Dispose();
                sessions.Remove(mon);
            }
            foreach (var mon in wanted.Where(m => !sessions.ContainsKey(m)))
            {
                try { sessions[mon] = Start(mon); LiquidGlass.Trace($"session start monitor={mon}"); }
                catch (Exception e) { CrashLogNote(e); LiquidGlass.Disable(); }
            }
        }
    }

    static Session Start(nint monitor)
    {
        var mi = new MONITORINFO { cbSize = Marshal.SizeOf<MONITORINFO>() };
        GetMonitorInfo(monitor, ref mi);
        var factory = ActivationFactory.Get("Windows.Graphics.Capture.GraphicsCaptureItem");
        var interop = (IGraphicsCaptureItemInterop)Marshal.GetObjectForIUnknown(factory.ThisPtr);
        var itemPtr = interop.CreateForMonitor(monitor, new Guid("79C3F95B-31F7-4EC2-A464-632EF5D30760"));
        var item = GraphicsCaptureItem.FromAbi(itemPtr);
        Marshal.Release(itemPtr);
        var pool = Direct3D11CaptureFramePool.CreateFreeThreaded(device, WinDX.DirectXPixelFormat.B8G8R8A8UIntNormalized, 2, item.Size);
        var capture = pool.CreateCaptureSession(item);
        capture.IsCursorCaptureEnabled = false;
        capture.IsBorderRequired = false;
        var session = new Session(monitor, (mi.Monitor.L, mi.Monitor.T), pool, capture);
        pool.FrameArrived += (sender, _) => Draw(session, sender);
        capture.StartCapture();
        return session;
    }

    static void Draw(Session session, Direct3D11CaptureFramePool pool)
    {
        using var frame = pool.TryGetNextFrame();
        if (frame is null || device is null) return;
        using var bitmap = CanvasBitmap.CreateFromDirect3D11Surface(device, frame.Surface);
        Target[] mine;
        lock (gate) mine = targets.Where(t => IsWindowVisible(t.Hwnd) && MonitorFromWindow(t.Hwnd, 2) == session.Monitor).ToArray();
        foreach (var t in mine)
        {
            if (t.Frozen) continue;
            // A frame taken while the window could still be seen would put the bar inside its own glass.
            if (t.ExcludedTick == 0 || Environment.TickCount64 - t.ExcludedTick < 400) continue; // DWM takes a few frames to drop the window from capture
            var p = new POINT();
            ClientToScreen(t.Hwnd, ref p);
            GetClientRect(t.Hwnd, out var rc);
            int w = rc.R - rc.L, h = rc.B - rc.T;
            if (w <= 0 || h <= 0) continue;
            if (t.Surface.SizeInt32.Width != w || t.Surface.SizeInt32.Height != h) CanvasComposition.Resize(t.Surface, new Size(w, h));
            using var ds = CanvasComposition.CreateDrawingSession(t.Surface, new Rect(0, 0, w, h), 96);
            ds.DrawImage(bitmap, new Rect(0, 0, w, h), new Rect(p.X - session.Origin.X, p.Y - session.Origin.Y, w, h));
            if (t.Frames == 0) LiquidGlass.Trace($"first frame {w}x{h} at {p.X},{p.Y}");
            if (t.Frames++ == 0) t.FirstTick = Environment.TickCount64;
            // Hold the backdrop once the bar has laid out and settled, then let screenshots see the window.
            if (captureMode && Environment.TickCount64 - t.FirstTick > 1500) { t.Frozen = true; SetWindowDisplayAffinity(t.Hwnd, 0); }
        }
    }

    static void CrashLogNote(Exception e) =>
        LiquidGlass.Trace($"liquid glass: desktop capture refused, blur glass kept: {e.Message}");
}
