using System.Numerics;
using System.Runtime.InteropServices;
using Microsoft.UI.Composition;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Hosting;
using Windows.Foundation;

namespace OpenSkydive.CommandBar;

/// <summary>
/// The desktop under one window's liquid glass. The glass brushes refract what XAML draws behind them, so in liquid
/// mode the window paints its own backdrop: <see cref="DesktopFeed"/>'s copy of the desktop fills the bottom of the
/// content, and the window's region is cut to the glass shapes grown by <see cref="Reach"/> in place of the clear
/// system backdrop and DWM frame. The cut runs through desktop-copy pixels, so its hard edge never shows.
/// </summary>
sealed class LiquidLayer
{
    /// <summary>How far past each shape the window reaches (DIP): the bezel samples outside, the drop shadow shows, and gaps stay clickable.</summary>
    const float Reach = 28;

    [DllImport("gdi32.dll")] static extern nint CreateRoundRectRgn(int l, int t, int r, int b, int w, int h);
    [DllImport("gdi32.dll")] static extern nint CreateRectRgn(int l, int t, int r, int b);
    [DllImport("gdi32.dll")] static extern int CombineRgn(nint dst, nint a, nint b, int mode);
    [DllImport("gdi32.dll")] static extern bool DeleteObject(nint obj);
    [DllImport("user32.dll")] static extern int SetWindowRgn(nint hwnd, nint rgn, bool redraw);
    [StructLayout(LayoutKind.Sequential)] struct MARGINS { public int L, R, T, B; }
    [DllImport("dwmapi.dll")] static extern int DwmExtendFrameIntoClientArea(nint hwnd, ref MARGINS m);

    readonly nint hwnd;
    readonly UIElement content;
    readonly DesktopFeed.Target target;
    readonly SpriteVisual sprite;
    readonly Canvas host = new() { IsHitTestVisible = false };
    string regionKey = "";

    public LiquidLayer(Window window, nint hwnd)
    {
        this.hwnd = hwnd;
        content = (UIElement)window.Content;
        var grid = new Grid();
        window.Content = grid;
        grid.Children.Add(host);
        grid.Children.Add(content);
        window.SystemBackdrop = null;
        // The window is opaque now (it shows the desktop copy); the region does the shaping the clear frame did.
        var none = new MARGINS();
        DwmExtendFrameIntoClientArea(hwnd, ref none);

        var compositor = ElementCompositionPreview.GetElementVisual(host).Compositor;
        target = DesktopFeed.Subscribe(hwnd, compositor, window.DispatcherQueue);
        var feed = compositor.CreateSurfaceBrush(target.Surface);
        feed.Stretch = CompositionStretch.Fill;
        sprite = compositor.CreateSpriteVisual();
        sprite.Brush = feed;
        sprite.RelativeSizeAdjustment = Vector2.One;
        ElementCompositionPreview.SetElementChildVisual(host, sprite);
    }

    /// <summary>Tears down the opaque desktop-copy layer and restores the transparent DWM frame and blur backdrop.</summary>
    public void Revert(Window window, Microsoft.UI.Xaml.Media.SystemBackdrop fallbackBackdrop)
    {
        DesktopFeed.Unsubscribe(target);
        SetWindowRgn(hwnd, 0, true);
        var full = new MARGINS { L = -1, R = -1, T = -1, B = -1 };
        DwmExtendFrameIntoClientArea(hwnd, ref full);
        if (window.Content is Grid g)
        {
            g.Children.Remove(content);
            g.Children.Remove(host);
        }
        window.Content = content;
        window.SystemBackdrop = fallbackBackdrop;
    }

    /// <summary>Cuts the window to these rounded rectangles (window pixels), grown by the reach.</summary>
    public void SetShapes(IReadOnlyList<(Rect Rect, float Radius)> shapes, double rasterScale)
    {
        DesktopFeed.Reconcile(); // a window that just showed starts its backdrop at once
        var reach = (int)Math.Round(Reach * Math.Max(rasterScale, 0.5));
        var key = string.Join(";", shapes.Select(s => $"{s.Rect.X},{s.Rect.Y},{s.Rect.Width},{s.Rect.Height},{s.Radius}"));
        if (key == regionKey) return;
        regionKey = key;
        var region = CreateRectRgn(0, 0, 0, 0);
        foreach (var (r, radius) in shapes)
        {
            var d = (int)Math.Round(2 * (radius + reach));
            var part = CreateRoundRectRgn((int)r.X - reach, (int)r.Y - reach, (int)(r.X + r.Width) + reach + 1, (int)(r.Y + r.Height) + reach + 1, d, d);
            CombineRgn(region, region, part, 2); // RGN_OR
            DeleteObject(part);
        }
        // The system owns the region after this call; an empty list leaves the window with nothing to show.
        SetWindowRgn(hwnd, region, true);
        LiquidGlass.Trace($"region shapes={shapes.Count} reach={reach}");
    }
}
