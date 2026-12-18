using Microsoft.UI.Dispatching;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// One-time notices from OpenSkydive (docs/account.md "Notices"), as the macOS AccountNotice.swift: the service pulls
/// them with the account, this window shows the first one once in the interface language and marks it seen, and
/// "Chat with support" opens the support window. Looked for 20 s after launch, then every 5 minutes.
/// </summary>
public sealed class NoticeWindow : Window
{
    static NoticeWindow? _open;
    static DispatcherQueueTimer? _timer;

    public static void StartPolling(DispatcherQueue dispatcher, Action openSupport)
    {
        _timer = dispatcher.CreateTimer();
        _timer.Interval = TimeSpan.FromSeconds(20);
        _timer.Tick += (t, _) => { t.Interval = TimeSpan.FromMinutes(5); _ = CheckOnce(openSupport); };
        _timer.Start();
    }

    public static async Task CheckOnce(Action openSupport)
    {
        if (_open != null) return;
        AccountStatus s;
        try { s = await AccountClient.Status(); } catch { return; }
        if (!s.SignedIn || s.Notices.Count == 0 || _open != null) return;
        _open = new NoticeWindow(s.Notices[0], openSupport);
        _open.Closed += (_, _) => _open = null;
        _open.Activate();
    }

    readonly AccountNotice notice;
    bool marked;

    NoticeWindow(AccountNotice notice, Action openSupport)
    {
        this.notice = notice;
        WindowChrome.Configure(this, Loc.T("Notice_Title"), 420, 230, resizable: false);
        var stack = new StackPanel { Spacing = 12, Padding = new Thickness(24, 48, 24, 24) };
        var head = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 10 };
        var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.png");
        if (File.Exists(iconPath)) head.Children.Add(new Image { Source = new BitmapImage(new Uri(iconPath)), Width = 36, Height = 36 });
        head.Children.Add(new TextBlock { Text = notice.Title, FontSize = 18, FontWeight = Microsoft.UI.Text.FontWeights.Bold, VerticalAlignment = VerticalAlignment.Center, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        stack.Children.Add(head);
        stack.Children.Add(new TextBlock { Text = notice.Body, FontSize = 13, TextWrapping = TextWrapping.Wrap, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Right };
        if (notice.Action == "support_chat")
        {
            buttons.Children.Add(WindowChrome.MakeMacButton(Loc.T("Notice_Later"), Close));
            var chat = new Button { Content = Loc.T("Notice_Support"), Style = (Style)Application.Current.Resources["AccentButtonStyle"] };
            chat.Click += (_, _) => { Close(); openSupport(); };
            buttons.Children.Add(chat);
        }
        else
        {
            var ok = new Button { Content = Loc.T("Notice_OK"), Style = (Style)Application.Current.Resources["AccentButtonStyle"] };
            ok.Click += (_, _) => Close();
            buttons.Children.Add(ok);
        }
        stack.Children.Add(buttons);
        Content = new Grid { RequestedTheme = ElementTheme.Dark, Background = new SolidColorBrush(WindowChrome.BgWindow), Children = { stack } };
        // Any way out marks it seen, so it never shows twice.
        Closed += (_, _) => { if (!marked) { marked = true; _ = AccountClient.NoticeSeen(this.notice.Id).ContinueWith(_ => { }); } };
    }
}
