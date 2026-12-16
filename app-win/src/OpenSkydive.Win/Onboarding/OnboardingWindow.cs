using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using OpenSkydive.Win.Shell;
using Windows.UI;

namespace OpenSkydive.Win.Onboarding;

/// <summary>
/// Three-page onboarding window matching macOS OnboardingView (1000x660 dark stage #0A0A0A,
/// warm flame/ember glow, top pager dashes 28/18x4, 64px brand badge + 44pt bold gradient headline,
/// 54px capsule primary button #FD3717->#FD6C26).
/// </summary>
public sealed class OnboardingWindow : Window
{
    private const int PageCount = 3;
    private static readonly Color Flame = WindowChrome.Hex(0xFD3717);
    private static readonly Color Ember = WindowChrome.Hex(0xFD6C26);
    private static readonly Color Peach = WindowChrome.Hex(0xFDC799);
    private static readonly Color Cream = WindowChrome.Hex(0xFCE8D4);
    private static readonly Color Secondary = Color.FromArgb(158, 255, 255, 255);

    private readonly Action _onFinish;
    private readonly StackPanel _pager = new() { Orientation = Orientation.Horizontal, Spacing = 8, HorizontalAlignment = HorizontalAlignment.Center };
    private readonly Grid _stage = new();
    private int _page;

    public OnboardingWindow(int startPage, Action onFinish)
    {
        _page = Math.Clamp(startPage, 0, PageCount - 1);
        _onFinish = onFinish;

        WindowChrome.Configure(this, Loc.T("Onboarding_Title"), 1000, 660, resizable: false);

        var bgBrush = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0.5, 0),
            EndPoint = new Windows.Foundation.Point(0.5, 1)
        };
        bgBrush.GradientStops.Add(new GradientStop { Color = WindowChrome.Hex(0x0B0B0D), Offset = 0.0 });
        bgBrush.GradientStops.Add(new GradientStop { Color = Color.FromArgb(255, 18, 12, 11), Offset = 0.72 });
        bgBrush.GradientStops.Add(new GradientStop { Color = Color.FromArgb(255, 42, 18, 12), Offset = 1.0 });

        var root = new Grid
        {
            RequestedTheme = ElementTheme.Dark,
            Background = bgBrush
        };
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });

        _pager.Margin = new Thickness(0, 18, 0, 6);
        Grid.SetRow(_pager, 0);
        root.Children.Add(_pager);

        Grid.SetRow(_stage, 1);
        root.Children.Add(_stage);

        Content = root;
        Render();
    }

    public void GoToPage(int page)
    {
        _page = Math.Clamp(page, 0, PageCount - 1);
        Render();
    }

    private void Render()
    {
        _pager.Children.Clear();
        for (var i = 0; i < PageCount; i++)
        {
            var idx = i;
            var dash = new Button
            {
                Width = i == _page ? 28 : 18,
                Height = 4,
                MinWidth = 0,
                MinHeight = 0,
                Padding = new Thickness(0),
                CornerRadius = new CornerRadius(2),
                BorderThickness = new Thickness(0),
                Background = new SolidColorBrush(Color.FromArgb((byte)(i == _page ? 242 : 72), 255, 255, 255))
            };
            dash.Click += (_, _) => GoToPage(idx);
            _pager.Children.Add(dash);
        }

        _stage.Children.Clear();
        _stage.Children.Add(_page switch
        {
            0 => BuildWelcomePage(),
            1 => BuildRequirementsPage(),
            _ => BuildShortcutsPage()
        });
    }

    private UIElement BuildWelcomePage()
    {
        var grid = new Grid { Padding = new Thickness(48, 28, 48, 36), RowSpacing = 20 };
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        grid.Children.Add(MakeHeader(Loc.T("Onb_WelcomeTitle"), Loc.T("Onb_WelcomeSubtitle")));

        var mid = new Grid { ColumnSpacing = 44, VerticalAlignment = VerticalAlignment.Center };
        mid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(380) });
        mid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });

        var features = new StackPanel { Spacing = 8, VerticalAlignment = VerticalAlignment.Center };
        features.Children.Add(MakeFeatureItem("\uE720", Loc.T("Onb_Feature1"), active: true));
        features.Children.Add(MakeFeatureItem("\uE737", Loc.T("Onb_Feature2"), active: false));
        features.Children.Add(MakeFeatureItem("\uE8B0", Loc.T("Onb_Feature3"), active: false));
        Grid.SetColumn(features, 0);
        mid.Children.Add(features);

        var demo = new StackPanel { Spacing = 14 };
        demo.Children.Add(WindowChrome.MakePillBadge(Loc.T("Onb_DemoBarPrompt"), Ember));
        demo.Children.Add(new TextBlock
        {
            Text = Loc.T("Onb_DemoTask"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(WindowChrome.TextPrimary),
            TextWrapping = TextWrapping.Wrap
        });
        demo.Children.Add(new TextBlock
        {
            Text = Loc.T("Onb_DemoStatus"),
            FontSize = 13,
            Foreground = new SolidColorBrush(Secondary),
            TextWrapping = TextWrapping.Wrap
        });
        var demoCard = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(20, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(30, 255, 255, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(18),
            Padding = new Thickness(24),
            Child = demo
        };
        Grid.SetColumn(demoCard, 1);
        mid.Children.Add(demoCard);

        Grid.SetRow(mid, 1);
        grid.Children.Add(mid);

        var nextBtn = MakePrimaryButton(Loc.T("Onb_Next"), () => GoToPage(1));
        nextBtn.HorizontalAlignment = HorizontalAlignment.Right;
        Grid.SetRow(nextBtn, 2);
        grid.Children.Add(nextBtn);
        return grid;
    }

    private UIElement BuildRequirementsPage()
    {
        var grid = new Grid { Padding = new Thickness(48, 28, 48, 28), RowSpacing = 18 };
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        grid.Children.Add(MakeHeader(Loc.T("Onb_ReqTitle"), Loc.T("Onb_ReqSubtitle")));

        var listStack = new StackPanel { Spacing = 14 };
        var card = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(18, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(26, 255, 255, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(18),
            Padding = new Thickness(20),
            Child = listStack
        };
        Grid.SetRow(card, 1);
        grid.Children.Add(card);

        var continueBtn = MakePrimaryButton(Loc.T("Onb_Continue"), () => GoToPage(2));
        continueBtn.IsEnabled = false;
        var laterBtn = new Button { Content = Loc.T("Onb_SetUpLater"), Height = 44 };
        laterBtn.Click += (_, _) => GoToPage(2);
        var recheckBtn = new Button { Content = Loc.T("Requirements_Recheck"), Height = 44 };

        async Task RefreshAsync()
        {
            listStack.Children.Clear();
            listStack.Children.Add(WindowChrome.MakeCaption(Loc.T("Requirements_Checking")));
            var r = await RequirementsChecker.CheckAsync();
            listStack.Children.Clear();
            listStack.Children.Add(MakeReqRow(Loc.T("Req_Helper"), r.HelperFound,
                r.HelperFound ? (r.HelperAnswers ? Loc.T("Req_HelperAnswering") : r.HelperPath) : Loc.T("Req_HelperMissing")));
            listStack.Children.Add(MakeReqRow(Loc.T("Req_Session"), r.InteractiveSession,
                r.InteractiveSession ? Loc.Format("Req_SessionOk", r.SessionId) : Loc.T("Req_SessionFail")));
            listStack.Children.Add(MakeReqRow(Loc.T("Req_Integrity"), r.NormalIntegrity,
                r.NormalIntegrity ? Loc.T("Req_IntegrityOk") : Loc.Format("Req_IntegrityWarn", r.IntegrityLevel)));
            listStack.Children.Add(WindowChrome.MakeCaption(Loc.T("Requirements_NoTccNote")));
            continueBtn.IsEnabled = r.AllReady;
        }
        recheckBtn.Click += (_, _) => _ = RefreshAsync();
        _ = RefreshAsync();

        var footer = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12, HorizontalAlignment = HorizontalAlignment.Right };
        footer.Children.Add(recheckBtn);
        footer.Children.Add(laterBtn);
        footer.Children.Add(continueBtn);
        Grid.SetRow(footer, 2);
        grid.Children.Add(footer);
        return grid;
    }

    private UIElement BuildShortcutsPage()
    {
        var prefs = AppPrefs.Shared;
        var grid = new Grid { Padding = new Thickness(48, 28, 48, 36), RowSpacing = 20 };
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        grid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        grid.Children.Add(MakeHeader(Loc.T("Onb_ShortcutsTitle"), Loc.T("Onb_ShortcutsSubtitle")));

        var list = new StackPanel { Spacing = 16, VerticalAlignment = VerticalAlignment.Center };
        list.Children.Add(MakeShortcutRow(prefs.LauncherHotkey, Loc.T("Onb_KeyOpen")));
        list.Children.Add(MakeShortcutRow(prefs.VoiceKey, Loc.T("Onb_KeyVoice")));
        list.Children.Add(MakeShortcutRow(prefs.StopHotkey, Loc.T("Onb_KeyStop")));
        var card = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(18, 255, 255, 255)),
            BorderBrush = new SolidColorBrush(Color.FromArgb(26, 255, 255, 255)),
            BorderThickness = new Thickness(1),
            CornerRadius = new CornerRadius(18),
            Padding = new Thickness(24),
            Child = list
        };
        Grid.SetRow(card, 1);
        grid.Children.Add(card);

        var finishBtn = MakePrimaryButton(Loc.T("Onb_StartUsing"), _onFinish);
        finishBtn.HorizontalAlignment = HorizontalAlignment.Right;
        Grid.SetRow(finishBtn, 2);
        grid.Children.Add(finishBtn);
        return grid;
    }

    private static StackPanel MakeHeader(string title, string subtitle)
    {
        var headlineBrush = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0, 0.5),
            EndPoint = new Windows.Foundation.Point(1, 0.5)
        };
        headlineBrush.GradientStops.Add(new GradientStop { Color = Microsoft.UI.Colors.White, Offset = 0 });
        headlineBrush.GradientStops.Add(new GradientStop { Color = Cream, Offset = 0.55 });
        headlineBrush.GradientStops.Add(new GradientStop { Color = Peach, Offset = 1 });

        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 20 };
        var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.png");
        if (File.Exists(iconPath))
            row.Children.Add(new Image { Source = new BitmapImage(new Uri(iconPath)), Width = 64, Height = 64 });

        var text = new StackPanel { Spacing = 6, VerticalAlignment = VerticalAlignment.Center };
        text.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 44,
            FontWeight = Microsoft.UI.Text.FontWeights.Bold,
            Foreground = headlineBrush
        });
        text.Children.Add(new TextBlock
        {
            Text = subtitle,
            FontSize = 15,
            Foreground = new SolidColorBrush(Secondary),
            TextWrapping = TextWrapping.Wrap
        });
        row.Children.Add(text);
        return row;
    }

    private static UIElement MakeFeatureItem(string glyph, string title, bool active)
    {
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 18 };
        row.Children.Add(new FontIcon
        {
            Glyph = glyph,
            FontSize = 24,
            Width = 44,
            Foreground = new SolidColorBrush(active ? Microsoft.UI.Colors.White : Secondary)
        });
        row.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 18,
            FontWeight = Microsoft.UI.Text.FontWeights.Medium,
            VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(active ? Microsoft.UI.Colors.White : Secondary),
            TextWrapping = TextWrapping.Wrap,
            MaxWidth = 280
        });
        return new Border
        {
            Background = new SolidColorBrush(Color.FromArgb((byte)(active ? 23 : 0), 255, 255, 255)),
            CornerRadius = new CornerRadius(18),
            Padding = new Thickness(20, 18, 20, 18),
            Child = row
        };
    }

    private static Grid MakeReqRow(string title, bool ok, string detail) =>
        WindowChrome.MakeLabeledRow(
            title,
            WindowChrome.MakePillBadge(ok ? Loc.T("Status_Ready") : Loc.T("Status_Check"), ok ? WindowChrome.StatusGreen : WindowChrome.StatusAmber),
            detail);

    private static Grid MakeShortcutRow(string keyText, string description) =>
        WindowChrome.MakeLabeledRow(description, WindowChrome.MakePillBadge(keyText, Ember));

    private static Button MakePrimaryButton(string text, Action onClick)
    {
        var grad = new LinearGradientBrush
        {
            StartPoint = new Windows.Foundation.Point(0, 0.5),
            EndPoint = new Windows.Foundation.Point(1, 0.5)
        };
        grad.GradientStops.Add(new GradientStop { Color = Flame, Offset = 0 });
        grad.GradientStops.Add(new GradientStop { Color = Ember, Offset = 1 });

        var content = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 12 };
        content.Children.Add(new TextBlock { Text = text, FontSize = 19, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold });
        content.Children.Add(new FontIcon { Glyph = "\uE72A", FontSize = 16, VerticalAlignment = VerticalAlignment.Center });

        var btn = new Button
        {
            Content = content,
            Height = 54,
            Padding = new Thickness(32, 0, 32, 0),
            CornerRadius = new CornerRadius(27),
            Background = grad,
            Foreground = new SolidColorBrush(Microsoft.UI.Colors.White),
            BorderBrush = new SolidColorBrush(Color.FromArgb(72, 255, 255, 255)),
            BorderThickness = new Thickness(1)
        };
        btn.Click += (_, _) => onClick();
        return btn;
    }
}
