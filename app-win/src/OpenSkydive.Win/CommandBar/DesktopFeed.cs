using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.UI.Composition;
using Microsoft.UI.Composition;
using Microsoft.UI.Dispatching;
using System.Runtime.InteropServices;
using Windows.Foundation;

namespace OpenSkydive.CommandBar;

/// <summary>
/// The live desktop behind the command bar's windows: each subscribed window gets a drawing surface and a
/// <see cref="MagnifierSource"/> that fills it with what is behind the window while the window is visible. The
/// windows themselves stay visible to screenshots and recordings.
/// </summary>
static class DesktopFeed
{
    [DllImport("user32.dll")] static extern bool IsWindowVisible(nint hwnd);

    public sealed class Target(nint hwnd, CompositionDrawingSurface surface)
    {
        public readonly nint Hwnd = hwnd;
        public readonly CompositionDrawingSurface Surface = surface;
        public int Frames;
        public MagnifierSource? Source;
    }

    static readonly object gate = new();
    static readonly List<Target> targets = [];
    static CanvasDevice? device;
    static DispatcherQueueTimer? timer;

    /// <summary>A surface the desktop under <paramref name="hwnd"/> is drawn into while the window is visible.</summary>
    public static Target Subscribe(nint hwnd, Compositor compositor, DispatcherQueue queue)
    {
        device ??= CanvasDevice.GetSharedDevice();
        var graphics = CanvasComposition.CreateCompositionGraphicsDevice(compositor, device);
        var surface = graphics.CreateDrawingSurface(new Size(1, 1),
            Microsoft.Graphics.DirectX.DirectXPixelFormat.B8G8R8A8UIntNormalized, Microsoft.Graphics.DirectX.DirectXAlphaMode.Premultiplied);
        var target = new Target(hwnd, surface);
        target.Source = new MagnifierSource(target, device, queue);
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

    /// <summary>Runs the magnifier of each visible window and stops the others (within 250 ms of a hide).</summary>
    public static void Reconcile()
    {
        lock (gate)
            foreach (var t in targets)
            {
                try { t.Source?.SetActive(IsWindowVisible(t.Hwnd)); }
                catch (Exception e) { LiquidGlass.Trace($"backdrop capture refused: {e.Message}"); t.Source = null; }
            }
    }
}
