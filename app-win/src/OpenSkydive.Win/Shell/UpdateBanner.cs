using System.Runtime.InteropServices;
using Microsoft.UI;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.Graphics;
using Windows.UI;
using WinRT.Interop;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Non-intrusive floating notification card shown near the bottom-right above the taskbar when an update
/// is ready or available. Uses WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW so it never steals focus.
/// </summary>
public sealed class UpdateBanner : Window
{
    private const int WidthDip = 352;
    private const int HeightDip = 122;

    private readonly UpdateCheck _updates;
    private readonly TextBlock _title;
    private readonly TextBlock _subtitle;
    private readonly Button _primaryBtn;
    private readonly Button _laterBtn;
    private readonly Border _progressTrack;
    private readonly Border _progressFill;

    public UpdateBanner(UpdateCheck updates)
    {
        _updates = updates;
        Title = Loc.T("Update_ReadyTitle");

        var hwnd = WindowNative.GetWindowHandle(this);
        var windowId = Win32Interop.GetWindowIdFromWindow(hwnd);
        var appWindow = AppWindow.GetFromWindowId(windowId);
        appWindow.IsShownInSwitchers = false;
        if (appWindow.Presenter is OverlappedPresenter p)
        {
            p.IsAlwaysOnTop = true;
            p.IsResizable = false;
            p.IsMinimizable = false;
            p.IsMaximizable = false;
            p.SetBorderAndTitleBar(false, false);
        }

        // Non-activating tool window so showing the banner never interrupts typing in another app.
        const int GwlExStyle = -20;
        const nint WsExToolWindow = 0x00000080;
        const nint WsExNoActivate = 0x08000000;
        var ex = GetWindowLongPtr(hwnd, GwlExStyle);
        SetWindowLongPtr(hwnd, GwlExStyle, ex | WsExToolWindow | WsExNoActivate);

        var root = new Border
        {
            RequestedTheme = ElementTheme.Dark,
            Background = new SolidColorBrush(Color.FromArgb(245, 28, 28, 30)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(46, 255, 255, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(14),
            Padding = new Thickness(14)
        };

        var grid = new Grid { ColumnSpacing = 12 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.png");
        if (File.Exists(iconPath))
        {
            var icon = new Image
            {
                Source = new BitmapImage(new Uri(iconPath)),
                Width = 40,
                Height = 40,
                VerticalAlignment = VerticalAlignment.Top
            };
            grid.Children.Add(icon);
        }

        var body = new StackPanel { Spacing = 5 };
        _title = new TextBlock
        {
            FontSize = 13.5,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(WindowChrome.TextPrimary)
        };
        _subtitle = new TextBlock
        {
            FontSize = 12,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
            TextWrapping = TextWrapping.Wrap
        };
        _progressFill = new Border
        {
            Width = 0,
            Height = 4,
            CornerRadius = new CornerRadius(2),
            HorizontalAlignment = HorizontalAlignment.Left,
            Background = new SolidColorBrush(Color.FromArgb(255, 10, 132, 255))
        };
        _progressTrack = new Border
        {
            Width = 260,
            Height = 4,
            CornerRadius = new CornerRadius(2),
            HorizontalAlignment = HorizontalAlignment.Left,
            Background = new SolidColorBrush(Color.FromArgb(40, 255, 255, 255)),
            Child = _progressFill,
            Visibility = Visibility.Collapsed
        };

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Spacing = 8,
            Margin = new Thickness(0, 4, 0, 0)
        };
        _laterBtn = WindowChrome.MakeMacButton(Loc.T("Update_Later"), Hide);
        _primaryBtn = WindowChrome.MakeMacButton(Loc.T("Update_InstallAndRestart"), OnPrimaryClick);
        _primaryBtn.Background = new SolidColorBrush(Color.FromArgb(255, 10, 132, 255));
        _primaryBtn.Foreground = new SolidColorBrush(Colors.White);
        buttons.Children.Add(_laterBtn);
        buttons.Children.Add(_primaryBtn);

        body.Children.Add(_title);
        body.Children.Add(_subtitle);
        body.Children.Add(_progressTrack);
        body.Children.Add(buttons);
        Grid.SetColumn(body, 1);
        grid.Children.Add(body);
        root.Child = grid;
        Content = root;

        _updates.StateChanged += OnStateChanged;
        Closed += (_, _) => _updates.StateChanged -= OnStateChanged;
        Refresh();
        PositionBottomRight(hwnd, appWindow);
    }

    public void ShowNoActivate()
    {
        Refresh();
        var hwnd = WindowNative.GetWindowHandle(this);
        var appWindow = AppWindow.GetFromWindowId(Win32Interop.GetWindowIdFromWindow(hwnd));
        PositionBottomRight(hwnd, appWindow);
        ShowWindow(hwnd, 4 /* SW_SHOWNOACTIVATE */);
    }

    public void Hide()
    {
        var hwnd = WindowNative.GetWindowHandle(this);
        ShowWindow(hwnd, 0 /* SW_HIDE */);
    }

    private void OnStateChanged() => DispatcherQueue.TryEnqueue(Refresh);

    private void Refresh()
    {
        var rel = _updates.Release;
        _progressTrack.Visibility = Visibility.Collapsed;
        _primaryBtn.Visibility = Visibility.Visible;
        _primaryBtn.IsEnabled = true;

        switch (_updates.Stage)
        {
            case UpdateStage.Ready when rel != null:
                _title.Text = Loc.T("Update_ReadyTitle");
                _subtitle.Text = Loc.Format("Update_ReadyDetail", rel.Version);
                _primaryBtn.Content = Loc.T("Update_InstallAndRestart");
                break;
            case UpdateStage.Available when rel != null:
                _title.Text = Loc.T("Update_AvailableTitle");
                _subtitle.Text = Loc.Format("Update_AvailableDetail", rel.Version);
                _primaryBtn.Content = Loc.T("Update_Download");
                break;
            case UpdateStage.Downloading when rel != null:
                var pct = (int)Math.Round(_updates.Progress * 100);
                _title.Text = Loc.T("Update_DownloadingTitle");
                _subtitle.Text = Loc.Format("Update_DownloadingDetail", rel.Version, pct);
                _progressFill.Width = Math.Max(4, 260.0 * pct / 100.0);
                _progressTrack.Visibility = Visibility.Visible;
                _primaryBtn.Content = Loc.T("Update_InstallingShort");
                _primaryBtn.IsEnabled = false;
                break;
            case UpdateStage.Verifying when rel != null:
                _title.Text = Loc.T("Update_VerifyingTitle");
                _subtitle.Text = Loc.Format("Update_VerifyingDetail", rel.Version);
                _primaryBtn.Content = Loc.T("Update_InstallingShort");
                _primaryBtn.IsEnabled = false;
                break;
            case UpdateStage.Installing when rel != null:
                _title.Text = Loc.T("Update_InstallingTitle");
                _subtitle.Text = Loc.Format("Update_RestartingDetail", rel.Version);
                _primaryBtn.Content = Loc.T("Update_InstallingShort");
                _primaryBtn.IsEnabled = false;
                break;
            case UpdateStage.Failed:
                _title.Text = Loc.T("Update_FailedTitle");
                _subtitle.Text = _updates.ErrorMessage ?? Loc.T("Update_InstallFailed");
                _primaryBtn.Content = rel != null ? Loc.T("Update_Retry") : Loc.T("Menu_CheckForUpdates");
                break;
            default:
                _title.Text = Loc.T("Update_UpToDate");
                _subtitle.Text = Loc.Format("Update_UpToDateDetail", UpdateCheck.Current);
                _primaryBtn.Visibility = Visibility.Collapsed;
                break;
        }
    }

    private void OnPrimaryClick()
    {
        switch (_updates.Stage)
        {
            case UpdateStage.Ready:
                Hide();
                _updates.InstallAndRestart();
                break;
            case UpdateStage.Available or UpdateStage.Failed when _updates.Release is { } r:
                _ = _updates.DownloadAsync(r);
                break;
            default:
                _ = _updates.CheckAsync();
                break;
        }
    }

    private static void PositionBottomRight(nint hwnd, AppWindow appWindow)
    {
        var dpi = GetDpiForWindow(hwnd);
        var scale = dpi > 0 ? dpi / 96.0 : 1.0;
        var w = (int)Math.Round(WidthDip * scale);
        var h = (int)Math.Round(HeightDip * scale);
        var area = DisplayArea.GetFromWindowId(appWindow.Id, DisplayAreaFallback.Primary).WorkArea;
        var margin = (int)Math.Round(16 * scale);
        appWindow.MoveAndResize(new RectInt32(area.X + area.Width - w - margin, area.Y + area.Height - h - margin, w, h));
    }

    [DllImport("user32.dll")] private static extern bool ShowWindow(nint hwnd, int cmdShow);
    [DllImport("user32.dll")] private static extern uint GetDpiForWindow(nint hwnd);
    [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] private static extern nint GetWindowLongPtr(nint hwnd, int idx);
    [DllImport("user32.dll", EntryPoint = "SetWindowLongPtrW")] private static extern nint SetWindowLongPtr(nint hwnd, int idx, nint val);
}
