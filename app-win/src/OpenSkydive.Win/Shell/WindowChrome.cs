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
/// Shared window setup (dark title bar, icon, work-area clamping) and dark glass surface helpers
/// matching OpenSkydive's macOS palette.
/// </summary>
public static class WindowChrome
{
    public static readonly Color BgWindow = Color.FromArgb(255, 20, 21, 24);
    public static readonly Color BgSidebar = Color.FromArgb(255, 26, 27, 31);
    public static readonly Color BgCard = Color.FromArgb(255, 34, 36, 42);
    public static readonly Color BorderSubtle = Color.FromArgb(36, 255, 255, 255);
    public static readonly Color TextPrimary = Color.FromArgb(255, 245, 246, 248);
    public static readonly Color TextSecondary = Color.FromArgb(255, 162, 166, 176);
    public static readonly Color BrandOrange = Color.FromArgb(255, 255, 122, 47);
    public static readonly Color StatusGreen = Color.FromArgb(255, 95, 216, 138);
    public static readonly Color StatusAmber = Color.FromArgb(255, 255, 181, 71);
    public static readonly Color StatusRed = Color.FromArgb(255, 255, 107, 107);

    public static void Configure(Window window, string title, int width, int height, bool resizable = false)
    {
        window.Title = title;
        window.ExtendsContentIntoTitleBar = true;
        var hwnd = WindowNative.GetWindowHandle(window);
        var windowId = Win32Interop.GetWindowIdFromWindow(hwnd);
        var appWindow = AppWindow.GetFromWindowId(windowId);

        var icoPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.ico");
        if (File.Exists(icoPath)) appWindow.SetIcon(icoPath);

        if (appWindow.Presenter is OverlappedPresenter presenter)
        {
            presenter.IsResizable = resizable;
            presenter.IsMaximizable = resizable;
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
            tb.ButtonHoverBackgroundColor = Color.FromArgb(40, 255, 255, 255);
            tb.ButtonHoverForegroundColor = Colors.White;
        }

        var display = DisplayArea.GetFromWindowId(windowId, DisplayAreaFallback.Primary);
        var work = display.WorkArea;
        var w = Math.Min(width, Math.Max(400, work.Width - 40));
        var h = Math.Min(height, Math.Max(320, work.Height - 40));
        var x = work.X + (work.Width - w) / 2;
        var y = work.Y + (work.Height - h) / 2;
        appWindow.MoveAndResize(new RectInt32(x, y, w, h));
    }

    public static Border MakeCard(UIElement child, Thickness? padding = null) => new()
    {
        Background = new SolidColorBrush(BgCard),
        BorderBrush = new SolidColorBrush(BorderSubtle),
        BorderThickness = new Thickness(1),
        CornerRadius = new CornerRadius(12),
        Padding = padding ?? new Thickness(16),
        Child = child
    };

    public static TextBlock MakeCaption(string text) => new()
    {
        Text = text,
        FontSize = 12,
        Foreground = new SolidColorBrush(TextSecondary),
        TextWrapping = TextWrapping.Wrap
    };

    public static TextBlock MakeSectionLabel(string text) => new()
    {
        Text = text,
        FontSize = 13,
        FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
        Foreground = new SolidColorBrush(TextSecondary),
        Margin = new Thickness(4, 14, 0, 6)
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

    public static Border MakeIconTile(string glyph, Color top, Color bottom, double size = 28)
    {
        var brush = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0, 0),
            EndPoint = new Windows.Foundation.Point(0, 1)
        };
        brush.GradientStops.Add(new GradientStop { Color = top, Offset = 0 });
        brush.GradientStops.Add(new GradientStop { Color = bottom, Offset = 1 });
        return new Border
        {
            Width = size,
            Height = size,
            CornerRadius = new CornerRadius(size * 0.25),
            Background = brush,
            Child = new FontIcon
            {
                Glyph = glyph,
                FontSize = size * 0.52,
                Foreground = new SolidColorBrush(Colors.White),
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            }
        };
    }

    public static Grid MakeLabeledRow(string label, FrameworkElement control, string? subtitle = null)
    {
        var grid = new Grid { ColumnSpacing = 16 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var left = new StackPanel { Spacing = 2, VerticalAlignment = VerticalAlignment.Center };
        left.Children.Add(new TextBlock { Text = label, FontSize = 14, Foreground = new SolidColorBrush(TextPrimary) });
        if (!string.IsNullOrEmpty(subtitle)) left.Children.Add(MakeCaption(subtitle));
        Grid.SetColumn(left, 0);
        grid.Children.Add(left);

        control.VerticalAlignment = VerticalAlignment.Center;
        Grid.SetColumn(control, 1);
        grid.Children.Add(control);
        return grid;
    }

    public static Color Hex(uint rgb) =>
        Color.FromArgb(255, (byte)((rgb >> 16) & 0xFF), (byte)((rgb >> 8) & 0xFF), (byte)(rgb & 0xFF));
}
