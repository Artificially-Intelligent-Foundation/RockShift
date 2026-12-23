using System.Globalization;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// The Account pane's sheets, as the macOS AccountPlansSheet.swift and AccountSheets.swift: the plans with checkout in
/// the browser (the free trial first: signed out its button starts it, during it the sheet shows the credits left and
/// what each plan adds), and the log-upload consent sheet, which lists every file before anything is sent.
/// </summary>
internal static class AccountDialogs
{
    /// <summary>Prices in yuan for a PC set to mainland China, else in US dollars.</summary>
    internal static string Currency => Environment.GetEnvironmentVariable("OPENSKYDIVE_CURRENCY")?.ToUpperInvariant() is "CNY" or "USD"
        ? Environment.GetEnvironmentVariable("OPENSKYDIVE_CURRENCY")!.ToUpperInvariant()
        : RegionInfo.CurrentRegion.TwoLetterISORegionName == "CN" ? "CNY" : "USD";

    internal static string Price(AccountPlan p) =>
        Currency == "CNY" && p.Cny is { } cny ? "¥" + Trim(cny) : "$" + Trim(p.Usd);

    /// <summary>A credit amount as the user reads it: whole, grouped, rounded down.</summary>
    internal static string Credits(double v) => ((long)Math.Floor(v)).ToString("N0", CultureInfo.InvariantCulture);

    static string Trim(double v) => v == Math.Round(v) ? ((int)v).ToString(CultureInfo.InvariantCulture) : v.ToString("0.0", CultureInfo.InvariantCulture);

    static ContentDialog Dialog(XamlRoot root, string title, UIElement body, double width) => new()
    {
        XamlRoot = root,
        RequestedTheme = ElementTheme.Dark,
        Title = title,
        Content = new ScrollViewer { Content = body, MaxHeight = 460, Width = width },
        CloseButtonText = Loc.T("Account_Close")
    };

    public static async Task ShowPlans(AccountPane pane, XamlRoot root)
    {
        var body = new StackPanel { Spacing = 14 };
        var s = pane.Current;
        var trialLeft = s.TrialCreditsLeft;
        var trialFirst = !s.SignedIn || trialLeft is not null;
        ContentDialog? dialogRef = null;
        if (!s.SignedIn)
            body.Children.Add(TrialBox(Loc.T("Account_TrialFirstTitle"), Loc.T("Account_TrialFirstDetail"), Loc.T("Account_StartTrial"),
                async () => { dialogRef?.Hide(); await pane.SignInFromPlans(); }));
        else if (trialLeft is { } left)
            body.Children.Add(TrialBox(Loc.Format("Account_TrialLeft", Credits(left)),
                Loc.Format("Account_TrialLeftDetail", s.PlanEndsAt is { Length: >= 10 } e ? e[..10] : "—"), Loc.T("Account_KeepTrial"),
                async () => { dialogRef?.Hide(); await pane.KeepTrial(); }));
        body.Children.Add(WindowChrome.MakeCaption(Loc.T("Account_PlansIntro"), 13));
        var cards = new Grid { ColumnSpacing = 12 };
        body.Children.Add(cards);
        var errorText = WindowChrome.MakeCaption("", 11);
        errorText.Foreground = new SolidColorBrush(WindowChrome.Hex(0xFF9F0A));
        body.Children.Add(errorText);
        var dialog = Dialog(root, Loc.T("Account_ChoosePlan"), body, 480);
        dialogRef = dialog;
        var busy = false;
        AccountPlansResult plansResult;
        try { plansResult = await AccountClient.Plans(); }
        catch (Exception e) { plansResult = new([], false, []); errorText.Text = e.Message; }
        var plans = plansResult.Plans;
        // Ask WeChat Pay / Alipay only when buying in CNY and the live server advertises wechat_pay.
        var askCnyMethod = Currency == "CNY" && plansResult.Live && plansResult.CnyMethods.Contains("wechat_pay");
        async Task Checkout(AccountPlan plan, string? method)
        {
            if (busy) return;
            busy = true;
            try
            {
                AccountPane.Open(await AccountClient.CheckoutUrl(plan.Id, Currency, method));
                pane.SetError(null);
                _ = pane.WatchPayment();
            }
            catch (Exception e) { errorText.Text = e.Message; }
            busy = false;
        }
        foreach (var (p, i) in plans.Select((p, i) => (p, i)))
        {
            cards.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var card = new StackPanel { Spacing = 8 };
            card.Children.Add(new TextBlock { Text = p.Name, FontSize = 14, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
            var price = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
            price.Children.Add(new TextBlock { Text = Price(p), FontSize = 26, FontWeight = Microsoft.UI.Text.FontWeights.Bold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
            price.Children.Add(new TextBlock { Text = Loc.T("Account_PerMonth"), FontSize = 13, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 5), Foreground = new SolidColorBrush(WindowChrome.TextSecondary) });
            card.Children.Add(price);
            if (p.Credits is > 0 and var credits)
            {
                card.Children.Add(new TextBlock { Text = Loc.Format("Account_PlanCredits", Credits(credits)), FontSize = 13, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
                if (trialLeft is { } have)
                {
                    // The smallest plan adds less than the trial already gave: say so plainly.
                    var smallest = credits <= plans.Where(x => x.Credits is > 0).Select(x => x.Credits!.Value).DefaultIfEmpty(credits).Min();
                    var adds = WindowChrome.MakeCaption(Loc.Format(smallest ? "Account_AddsOnly" : "Account_Adds", Credits(credits), Credits(have)), 11);
                    if (smallest) adds.Foreground = new SolidColorBrush(WindowChrome.Hex(0xFF9F0A));
                    card.Children.Add(adds);
                }
            }
            foreach (var f in p.Features) card.Children.Add(WindowChrome.MakeCaption("· " + f, 11));
            var current = pane.Current.Plan == p.Id;
            // While the trial is the main choice, buying is the second one.
            var buy = new Button { Content = Loc.T(current ? "Account_CurrentPlan" : "Account_Buy"), IsEnabled = !current, Margin = new Thickness(0, 8, 0, 0) };
            Microsoft.UI.Xaml.Automation.AutomationProperties.SetAutomationId(buy, $"buy-{p.Id}");
            if (!trialFirst) buy.Style = (Style)Application.Current.Resources["AccentButtonStyle"];
            buy.Click += async (_, _) =>
            {
                if (busy) return;
                if (!pane.Current.SignedIn) { dialog.Hide(); await pane.SignInFromPlans(); return; }
                if (askCnyMethod) { ShowPaymentFlyout(buy, p, m => _ = Checkout(p, m)); return; }
                await Checkout(p, null);
            };
            card.Children.Add(buy);
            var tile = new Border
            {
                Padding = new Thickness(12), MinHeight = 170, CornerRadius = new CornerRadius(16),
                Background = new SolidColorBrush(Windows.UI.Color.FromArgb(28, 255, 255, 255)), Child = card
            };
            Grid.SetColumn(tile, i);
            cards.Children.Add(tile);
        }
        await dialog.ShowAsync();
    }

    static void ShowPaymentFlyout(FrameworkElement anchor, AccountPlan plan, Action<string> onPick)
    {
        var flyout = new Flyout { Placement = Microsoft.UI.Xaml.Controls.Primitives.FlyoutPlacementMode.Top };
        var panel = new StackPanel { Spacing = 10, MinWidth = 220, RequestedTheme = ElementTheme.Dark };
        panel.Children.Add(new TextBlock
        {
            Text = Loc.T("Account_ChoosePaymentMethod"), FontSize = 14,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary)
        });
        panel.Children.Add(WindowChrome.MakeCaption($"{plan.Name} · {Price(plan)} {Loc.T("Account_PerMonth")}", 12));
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var wechat = new Button { Content = Loc.T("Account_WeChatPay"), Style = (Style)Application.Current.Resources["AccentButtonStyle"] };
        wechat.Click += (_, _) => { flyout.Hide(); onPick("wechat_pay"); };
        var alipay = new Button { Content = Loc.T("Account_Alipay") };
        alipay.Click += (_, _) => { flyout.Hide(); onPick("alipay"); };
        buttons.Children.Add(wechat);
        buttons.Children.Add(alipay);
        panel.Children.Add(buttons);
        flyout.Content = panel;
        flyout.ShowAt(anchor);
    }

    /// <summary>The trial box above the plans: a gift icon, the title and detail, and the main button.</summary>
    static Border TrialBox(string title, string detail, string button, Func<Task> action)
    {
        var grid = new Grid { ColumnSpacing = 14 };
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        grid.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        grid.Children.Add(new TextBlock { Text = "🎁", FontSize = 22, VerticalAlignment = VerticalAlignment.Center });
        var text = new StackPanel { Spacing = 4 };
        text.Children.Add(new TextBlock { Text = title, FontSize = 14, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, TextWrapping = TextWrapping.Wrap, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        text.Children.Add(WindowChrome.MakeCaption(detail, 12));
        Grid.SetColumn(text, 1);
        grid.Children.Add(text);
        var go = new Button { Content = button, Style = (Style)Application.Current.Resources["AccentButtonStyle"], VerticalAlignment = VerticalAlignment.Center };
        go.Click += async (_, _) => await action();
        Grid.SetColumn(go, 2);
        grid.Children.Add(go);
        return new Border { Padding = new Thickness(14), CornerRadius = new CornerRadius(14), Background = new SolidColorBrush(Windows.UI.Color.FromArgb(38, 10, 132, 255)), Child = grid };
    }

    public static async Task ShowLogs(XamlRoot root)
    {
        var body = new StackPanel { Spacing = 10 };
        body.Children.Add(WindowChrome.MakeCaption(Loc.T("Account_LogsIntro"), 13));
        var list = new StackPanel { Spacing = 4 };
        body.Children.Add(list);
        var note = new TextBox { PlaceholderText = Loc.T("Account_LogsNote"), AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, MinHeight = 60 };
        body.Children.Add(note);
        var result = new TextBlock { FontSize = 13, TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) };
        body.Children.Add(result);
        var dialog = Dialog(root, Loc.T("Account_SendLogs"), body, 440);
        dialog.PrimaryButtonText = Loc.T("Account_Send");
        dialog.DefaultButton = ContentDialogButton.Primary;
        List<AccountFile> files;
        try { files = await AccountClient.LogFiles(); }
        catch (Exception e) { files = []; result.Text = e.Message; }
        foreach (var f in files) list.Children.Add(WindowChrome.MakeLabeledRow(f.Name, WindowChrome.MakeCaption(Size(f.Bytes), 12)));
        dialog.IsPrimaryButtonEnabled = files.Count > 0;
        dialog.PrimaryButtonClick += async (d, args) =>
        {
            args.Cancel = true; // stay open to show the ticket
            var deferral = args.GetDeferral();
            d.IsPrimaryButtonEnabled = false;
            d.PrimaryButtonText = Loc.T("Account_Sending");
            try { result.Text = Loc.Format("Account_Sent", await AccountClient.SendLogs(note.Text)); }
            catch (Exception e) { result.Text = e.Message; d.IsPrimaryButtonEnabled = true; }
            d.PrimaryButtonText = Loc.T("Account_Send");
            deferral.Complete();
        };
        await dialog.ShowAsync();
    }

    static string Size(long bytes) => bytes switch
    {
        < 1000 => $"{bytes} B",
        < 1_000_000 => $"{bytes / 1000.0:0.#} KB",
        _ => $"{bytes / 1_000_000.0:0.#} MB"
    };
}
