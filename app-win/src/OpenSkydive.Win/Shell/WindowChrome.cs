using System.Runtime.InteropServices;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics;
using Windows.UI;
using WinRT.Interop;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Shared window setup (exact DWM visible frame sizing, dark title bar, no maximize button when fixed)
/// and neutral macOS-parity surface &amp; grouped-row helpers.
/// </summary>
public static class WindowChrome
{
    public static readonly Color BgWindow = Hex(0x141414);
    public static readonly Color BgSidebar = Hex(0x333332);
    public static readonly Color BgCard = Hex(0x181818);
    public static readonly Color BorderSubtle = Color.FromArgb(22, 255, 255, 255);
    public static readonly Color DividerColor = Color.FromArgb(20, 255, 255, 255);
    public static readonly Color TextPrimary = Color.FromArgb(255, 242, 242, 242);
    public static readonly Color TextSecondary = Color.FromArgb(168, 255, 255, 255);
    public static readonly Color BrandOrange = Hex(0xFF7A2F);
    public static readonly Color StatusGreen = Hex(0x5FD88A);
    public static readonly Color StatusAmber = Hex(0xFFB547);
    public static readonly Color StatusRed = Hex(0xFF6B6B);

    public static void Configure(Window window, string title, int visibleWidth, int visibleHeight, bool resizable = false)
    {
        window.Title = title;
        window.ExtendsContentIntoTitleBar = true;
        var hwnd = WindowNative.GetWindowHandle(window);
        var windowId = Win32Interop.GetWindowIdFromWindow(hwnd);
        var appWindow = AppWindow.GetFromWindowId(windowId);

        int dark = 1;
        DwmSetWindowAttribute(hwnd, 20 /* DWMWA_USE_IMMERSIVE_DARK_MODE */, ref dark, sizeof(int));

        var icoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.ico");
        if (File.Exists(icoPath)) appWindow.SetIcon(icoPath);

        if (appWindow.Presenter is OverlappedPresenter presenter)
        {
            presenter.IsResizable = resizable;
            presenter.IsMaximizable = resizable;
        }
        if (!resizable)
        {
            const int GwlStyle = -16;
            const nint WsMaximizeBox = 0x00010000;
            var style = GetWindowLongPtr(hwnd, GwlStyle);
            SetWindowLongPtr(hwnd, GwlStyle, style & ~WsMaximizeBox);
        }

        if (appWindow.TitleBar != null)
        {
            var tb = appWindow.TitleBar;
            tb.BackgroundColor = Colors.Transparent;
            tb.InactiveBackgroundColor = Colors.Transparent;
            tb.ForegroundColor = TextPrimary;
            tb.InactiveForegroundColor = TextSecondary;
            tb.ButtonBackgroundColor = Colors.Transparent;
            tb.ButtonInactiveBackgroundColor = Colors.Transparent;
            tb.ButtonForegroundColor = TextPrimary;
            tb.ButtonHoverBackgroundColor = Color.FromArgb(36, 255, 255, 255);
            tb.ButtonHoverForegroundColor = Colors.White;
        }

        var display = DisplayArea.GetFromWindowId(windowId, DisplayAreaFallback.Primary);
        var work = display.WorkArea;
        var targetW = Math.Min(visibleWidth, Math.Max(400, work.Width - 20));
        var targetH = Math.Min(visibleHeight, Math.Max(320, work.Height - 20));

        // Compensate for Windows 11 invisible resize shadow borders (typically 7px left/right/bottom)
        // so the visible DWM extended frame matches macOS logical points exactly.
        appWindow.Resize(new SizeInt32(targetW, targetH));
        var padW = 0;
        var padH = 0;
        if (GetWindowRect(hwnd, out var winRect) && DwmGetWindowAttribute(hwnd, 9 /* DWMWA_EXTENDED_FRAME_BOUNDS */, out RECT extRect, Marshal.SizeOf<RECT>()) == 0)
        {
            padW = Math.Max(0, (winRect.Right - winRect.Left) - (extRect.Right - extRect.Left));
            padH = Math.Max(0, (winRect.Bottom - winRect.Top) - (extRect.Bottom - extRect.Top));
        }
        else
        {
            padW = 14;
            padH = 7;
        }

        var finalW = targetW + padW;
        var finalH = targetH + padH;
        var x = work.X + (work.Width - finalW) / 2;
        var y = work.Y + (work.Height - finalH) / 2;
        appWindow.MoveAndResize(new RectInt32(x, y, finalW, finalH));
    }

    public static Border MakeCard(UIElement child, Thickness? padding = null, double radius = 10) => new()
    {
        Background = new SolidColorBrush(BgCard),
        BorderBrush = new SolidColorBrush(BorderSubtle),
        BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(radius),
        Padding = padding ?? new Thickness(14),
        Child = child
    };

    public static Border MakeGroupedCard(IEnumerable<UIElement> rows)
    {
        var stack = new StackPanel { Spacing = 0 };
        var first = true;
        foreach (var row in rows)
        {
            if (!first)
            {
                stack.Children.Add(new Border
                {
                    Height = 1,
                    Margin = new Thickness(14, 0, 14, 0),
                    Background = new SolidColorBrush(DividerColor)
                });
            }
            first = false;
            stack.Children.Add(new Border
            {
                MinHeight = 37,
                Padding = new Thickness(14, 7, 14, 7),
                Child = row
            });
        }
        return new Border
        {
            Background = new SolidColorBrush(BgCard),
            BorderBrush = new SolidColorBrush(BorderSubtle),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(10),
            Child = stack
        };
    }

    public static TextBlock MakeCaption(string text, double size = 11) => new()
    {
        Text = text,
        FontSize = size,
        Foreground = new SolidColorBrush(TextSecondary),
        TextWrapping = TextWrapping.Wrap
    };

    public static TextBlock MakeGroupFooter(string text) => new()
    {
        Text = text,
        FontSize = 11,
        Foreground = new SolidColorBrush(TextSecondary),
        TextWrapping = TextWrapping.Wrap,
        Margin = new Thickness(14, 4, 14, 6)
    };

    public static TextBlock MakeSectionLabel(string text) => new()
    {
        Text = text,
        FontSize = 12,
        FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
        Foreground = new SolidColorBrush(TextSecondary),
        Margin = new Thickness(14, 10, 0, 4)
    };

    public static Border MakePillBadge(string text, Color tint) => new()
    {
        HorizontalAlignment = HorizontalAlignment.Left,
        Background = new SolidColorBrush(Color.FromArgb(46, tint.R, tint.G, tint.B)),
        CornerRadius = new CornerRadius(999),
        Padding = new Thickness(10, 3, 10, 3),
        Child = new TextBlock
        {
            Text = text,
            FontSize = 11,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(tint)
        }
    };

    public static Border MakeKeycap(string text) => new()
    {
        Background = new SolidColorBrush(Color.FromArgb(255, 44, 44, 46)),
        BorderBrush = new SolidColorBrush(Color.FromArgb(36, 255, 255, 255)),
        BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(6),
        Padding = new Thickness(10, 4, 10, 4),
        Child = new TextBlock
        {
            Text = text,
            FontSize = 12,
            FontWeight = Microsoft.UI.Text.FontWeights.Medium,
            Foreground = new SolidColorBrush(TextPrimary)
        }
    };

    public static Grid MakeLabeledRow(string label, FrameworkElement control, string? subtitle = null)
    {
        var grid = new Grid { ColumnSpacing = 12 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var left = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
        left.Children.Add(new TextBlock
        {
            Text = label,
            FontSize = 13,
            Foreground = new SolidColorBrush(TextPrimary),
            TextWrapping = TextWrapping.Wrap
        });
        if (!string.IsNullOrEmpty(subtitle)) left.Children.Add(MakeCaption(subtitle, 11));
        Grid.SetColumn(left, 0);
        grid.Children.Add(left);

        control.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(control, 1);
        grid.Children.Add(control);
        return grid;
    }

    public static Color Hex(uint rgb) =>
        Color.FromArgb(255, (byte)((rgb >> 16) & 0xFF), (byte)((rgb >> 8) & 0xFF), (byte)(rgb & 0xFF));

    [StructLayout(LayoutKind.Sequential)]
    private struct RECT { public int Left, Top, Right, Bottom; }

    [DllImport("user32.dll")] private static extern bool GetWindowRect(nint hwnd, out RECT rect);
    [DllImport("dwmapi.dll")] private static extern int DwmGetWindowAttribute(nint hwnd, int attr, out RECT rect, int size);
    [DllImport("dwmapi.dll")] private static extern int DwmSetWindowAttribute(nint hwnd, int attr, ref int val, int size);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] private static extern nint GetWindowLongPtr(nint hwnd, int idx);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] private static extern nint SetWindowLongPtr(nint hwnd, int idx, nint val);
}
