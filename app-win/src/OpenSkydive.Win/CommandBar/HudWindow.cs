using System.Runtime.InteropServices;
using Microsoft.UI;
using Microsoft.UI.Composition;
using Microsoft.UI.Windowing;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Companion;
using OpenSkydive.Win.Shell;
using WinRT.Interop;

namespace OpenSkydive.CommandBar;

/// <summary>Transparent system backdrop so the borderless WinUI 3 HUD floats over the desktop.</summary>
sealed class TransparentBackdrop : SystemBackdrop
{
    [StructLayout(LayoutKind.Sequential)]
    struct DispatcherQueueOptions { public int dwSize, threadType, apartmentType; }

    [DllImport("CoreMessaging.dll")]
    static extern int CreateDispatcherQueueController(DispatcherQueueOptions options, out nint controller);

    static nint dispatcherQueueController;
    Windows.UI.Composition.Compositor? winCompositor;
    Windows.UI.Composition.CompositionColorBrush? brush;

    protected override void OnTargetConnected(ICompositionSupportsSystemBackdrop connectedTarget, XamlRoot xamlRoot)
    {
        if (Windows.System.DispatcherQueue.GetForCurrentThread() is null && dispatcherQueueController == 0)
        {
            var opts = new DispatcherQueueOptions { dwSize = Marshal.SizeOf<DispatcherQueueOptions>(), threadType = 2, apartmentType = 2 };
            CreateDispatcherQueueController(opts, out dispatcherQueueController);
        }
        winCompositor ??= new Windows.UI.Composition.Compositor();
        brush = winCompositor.CreateColorBrush(Windows.UI.Color.FromArgb(0, 0, 0, 0));
        connectedTarget.SystemBackdrop = brush;
    }

    protected override void OnTargetDisconnected(ICompositionSupportsSystemBackdrop disconnectedTarget)
    {
        disconnectedTarget.SystemBackdrop = null;
        brush?.Dispose();
        brush = null;
    }
}

/// <summary>
/// Borderless, topmost, transparent command bar window: summoned by the Settings shortcut (Ctrl+Space, or
/// Ctrl+Alt+Space where an input method owns it), stopped by Esc / the stop shortcut, voiced by Left Ctrl, scaled
/// 70–160 %, and non-activating unless typing.
/// </summary>
public sealed class HudWindow : IDisposable
{
    const double BaseWidth = 600;
    const double BaseHeight = 136;
    const double ExpandedExtra = 300;

    readonly Window window;
    readonly nint hwnd;
    readonly HudView view;
    readonly Canvas scaleHost;
    readonly ScaleTransform scaleTransform = new();
    readonly PanelFlight flight = new();
    readonly HotkeyCenter hotkeys;
    readonly VoiceKeyMonitor voiceKey;
    readonly CursorCompanion companion;
    readonly TaskBoard board = new();
    nint previousForeground;
    double scale = 1.0;
    bool visible;
    int placedX, placedY, placedW;
    bool hasPlaced;
    bool hasUserDragged;
    bool hasCliScale;
    bool focusPending;
    (bool WasVisible, string Draft)? beforeHold;

    public HudModel Model { get; }
    public bool IsVisible => visible;

    public HudWindow(string serviceUrl = "http://127.0.0.1:18790", Action? onOpenSettings = null)
    {
        window = new Window { Title = "OpenSkydive Command Bar", SystemBackdrop = new TransparentBackdrop() };
        hwnd = WindowNative.GetWindowHandle(window);
        ConfigureBorderlessTopmost();

        Model = new HudModel(window.DispatcherQueue, serviceUrl);
        companion = new CursorCompanion(window.DispatcherQueue);
        view = new HudView(Model, board, onOpenSettings ?? (() => { }), ResizeForContent);
        view.DragStarted += BeginWindowDrag;
        view.ScaleRequested += StepScale;
        view.EscapeRequested += HandleEscape;
        view.InputPressed += () => { if (visible) TakeKeyboard(); };
        view.RenderTransform = scaleTransform;
        view.RenderTransformOrigin = new Windows.Foundation.Point(0, 0);

        scaleHost = new Canvas { Background = new SolidColorBrush(Colors.Transparent) };
        scaleHost.Children.Add(view);
        window.Content = scaleHost;

        var cli = Environment.GetCommandLineArgs();
        for (var i = 0; i < cli.Length - 1; i++)
            if (cli[i].Equals("-hudScale", StringComparison.OrdinalIgnoreCase) && double.TryParse(cli[i + 1], out var s))
            {
                scale = HudScale.Clamp(s);
                scaleTransform.ScaleX = scaleTransform.ScaleY = scale;
                hasCliScale = true;
            }

        hotkeys = new HotkeyCenter(hwnd);
        hotkeys.RegisterFromPrefs(summon: Toggle, stop: () => Model.Stop());
        view.Refresh();

        voiceKey = new VoiceKeyMonitor(window.DispatcherQueue);
        voiceKey.Tapped += () => { if (Model.IsListening) Model.ToggleListening(); else { Show(takeKey: true); Model.StartVoice(continuous: true); } };
        voiceKey.HoldStarted += () =>
        {
            if (Model.IsListening) return;
            beforeHold = (visible, Model.Text);
            Show(takeKey: true);
            Model.StartVoice(continuous: false);
        };
        voiceKey.HoldEnded += () => { if (Model.IsListening) Model.ToggleListening(); };
        voiceKey.HoldAborted += () =>
        {
            if (beforeHold is not { } b) return;
            beforeHold = null;
            if (Model.IsListening) Model.Stop();
            Model.Text = b.Draft;
            if (!b.WasVisible && !Model.IsBusy) Hide();
        };
        voiceKey.Watch(VoiceKeyChoice.LeftControl);

        Model.StepReceived += (id, agent, pt, line) =>
        {
            companion.Follow(id, agent, pt, line);
            if (Model.Phase == HudPhase.Running && !id.StartsWith("mcp:", StringComparison.Ordinal))
                board.Remove(id);
            else
                board.Step(id, agent, line);
        };
        Model.RunStarted += () =>
        {
            if (!AppPrefs.Shared.KeepFocusInHud && !Model.IsListening)
            {
                SetNoActivate(true);
                RestorePreviousForeground();
            }
        };
        Model.RunEnded += id => { if (id is not null) companion.Dismiss(id, 1.8); };
        window.Activated += (_, e) =>
        {
            if (e.WindowActivationState != WindowActivationState.Deactivated && visible && focusPending)
                window.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, FocusInputNow);
            if (e.WindowActivationState == WindowActivationState.Deactivated && visible && !Model.IsBusy && string.IsNullOrEmpty(Model.Text))
                Hide();
        };
    }

    public void Toggle() { if (visible) Hide(); else Show(takeKey: true); }

    public void Show(bool takeKey = true)
    {
        var fg = HudWin32.GetForegroundWindow();
        if (fg != 0 && fg != hwnd) previousForeground = fg;

        SetNoActivate(!takeKey);
        PositionAndResize();
        if (takeKey)
        {
            window.Activate();
            TakeKeyboard();
        }
        else
        {
            window.AppWindow.Show(activateWindow: false);
        }
        if (window.AppWindow.Presenter is OverlappedPresenter p) p.IsAlwaysOnTop = true;
        HudWin32.SetWindowPos(hwnd, HudWin32.HWND_TOPMOST, 0, 0, 0, 0,
            HudWin32.SWP_NOMOVE | HudWin32.SWP_NOSIZE | HudWin32.SWP_NOACTIVATE | HudWin32.SWP_SHOWWINDOW);
        visible = true;
        var cli = Environment.GetCommandLineArgs();
        if (cli.Any(a => a.Equals("--agent-menu-open", StringComparison.OrdinalIgnoreCase)))
            view.SetAgentMenuOpen(true);
        window.DispatcherQueue.TryEnqueue(() => { view.Refresh(); ResizeForContent(); });
    }

    public void Hide()
    {
        if (!visible) return;
        visible = false;
        focusPending = false;
        flight.Land(view, () =>
        {
            HudWin32.ShowWindow(hwnd, HudWin32.SW_HIDE);
            RestorePreviousForeground();
        });
    }

    public void StepScale(int steps) { hasCliScale = false; SetScale(HudScale.Stepped(scale, steps)); }

    public void SetScale(double value)
    {
        if (hasCliScale) return;
        scale = HudScale.Clamp(value);
        scaleTransform.ScaleX = scaleTransform.ScaleY = scale;
        if (!visible) return;
        if (!hasUserDragged) PositionAndResize();
        else ResizeForContent();
    }

    public void PreviewCompanions() => companion.Preview();

    public void ApplyPreviewState(string state)
    {
        Model.ApplyPreview(state, board);
        view.Refresh();
        ResizeForContent();
    }

    /// <summary>
    /// Gives the bar the keyboard: drop the no-activate style, win the foreground from whatever app had it, and
    /// focus the text box once the window is active (a Focus call before activation is dropped).
    /// </summary>
    void TakeKeyboard()
    {
        SetNoActivate(false);
        focusPending = true;
        HudFocus.TakeForeground(hwnd);
        FocusInputNow();
        window.DispatcherQueue.TryEnqueue(Microsoft.UI.Dispatching.DispatcherQueuePriority.Low, FocusInputNow);
    }

    void FocusInputNow()
    {
        if (!visible && !focusPending) return;
        if (view.FocusInput() && HudWin32.GetForegroundWindow() == hwnd) focusPending = false;
    }

    void HandleEscape() { if (Model.IsBusy) Model.Stop(); else Hide(); }

    void ConfigureBorderlessTopmost()
    {
        if (window.AppWindow.Presenter is OverlappedPresenter p)
        {
            p.SetBorderAndTitleBar(false, false);
            p.IsResizable = false;
            p.IsMaximizable = false;
            p.IsMinimizable = false;
            p.IsAlwaysOnTop = true;
        }
        var style = HudWin32.GetWindowLong(hwnd, HudWin32.GWL_STYLE);
        HudWin32.SetWindowLong(hwnd, HudWin32.GWL_STYLE, style & ~(HudWin32.WS_CAPTION | HudWin32.WS_THICKFRAME | HudWin32.WS_BORDER));
        var ex = HudWin32.GetWindowLong(hwnd, HudWin32.GWL_EXSTYLE);
        HudWin32.SetWindowLong(hwnd, HudWin32.GWL_EXSTYLE, ex | HudWin32.WS_EX_TOOLWINDOW | HudWin32.WS_EX_TOPMOST);

        int corner = HudWin32.DWMWCP_DONOTROUND;
        uint borderNone = HudWin32.DWMWA_COLOR_NONE;
        HudWin32.DwmSetWindowAttribute(hwnd, HudWin32.DWMWA_WINDOW_CORNER_PREFERENCE, ref corner, sizeof(int));
        HudWin32.DwmSetWindowAttribute(hwnd, HudWin32.DWMWA_BORDER_COLOR, ref borderNone, sizeof(uint));
        var margins = new HudWin32.MARGINS { Left = -1, Right = -1, Top = -1, Bottom = -1 };
        HudWin32.DwmExtendFrameIntoClientArea(hwnd, ref margins);
    }

    void SetNoActivate(bool noActivate)
    {
        var ex = HudWin32.GetWindowLong(hwnd, HudWin32.GWL_EXSTYLE);
        var next = noActivate ? (ex | HudWin32.WS_EX_NOACTIVATE) : (ex & ~HudWin32.WS_EX_NOACTIVATE);
        if (next != ex) HudWin32.SetWindowLong(hwnd, HudWin32.GWL_EXSTYLE, next);
    }

    void PositionAndResize()
    {
        var (wPx, hPx) = TargetPixelSize();
        var (x, y, _) = HudPlacement.ComputePosition(wPx, hPx);
        placedX = x;
        placedY = y;
        placedW = wPx;
        hasPlaced = true;
        HudWin32.SetWindowPos(hwnd, HudWin32.HWND_TOPMOST, x, y, wPx, hPx, HudWin32.SWP_NOACTIVATE);
    }

    void ResizeForContent()
    {
        if (!visible) return;
        var (wPx, hPx) = TargetPixelSize();
        if (!hasPlaced) { PositionAndResize(); return; }
        var newX = placedX + (placedW - wPx) / 2;
        placedX = newX;
        placedW = wPx;
        HudWin32.SetWindowPos(hwnd, HudWin32.HWND_TOPMOST, placedX, placedY, wPx, hPx, HudWin32.SWP_NOACTIVATE);
    }

    (int W, int H) TargetPixelSize()
    {
        var dpi = Math.Max(96u, HudWin32.GetDpiForWindow(hwnd));
        var dipH = BaseHeight + (Model.Expanded ? ExpandedExtra : 0) + board.HeightForItems();
        return ((int)Math.Ceiling(BaseWidth * scale * dpi / 96.0), (int)Math.Ceiling(dipH * scale * dpi / 96.0));
    }

    void BeginWindowDrag()
    {
        HudWin32.ReleaseCapture();
        HudWin32.SendMessage(hwnd, 0x00A1 /* WM_NCLBUTTONDOWN */, 2 /* HTCAPTION */, 0);
        var pos = window.AppWindow.Position;
        placedX = pos.X;
        placedY = pos.Y;
        hasPlaced = true;
        hasUserDragged = true;
        HudPlacement.Save(pos.X, pos.Y);
    }

    void RestorePreviousForeground()
    {
        if (previousForeground != 0 && previousForeground != hwnd)
            HudWin32.SetForegroundWindow(previousForeground);
    }

    public void Dispose()
    {
        hotkeys.Dispose();
        voiceKey.Dispose();
        companion.Dispose();
        Model.Dispose();
        window.Close();
    }
}
