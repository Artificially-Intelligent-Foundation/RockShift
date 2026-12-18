using System.Globalization;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// The Account pane's sheets, as the macOS AccountSheets.swift: the plans with checkout in the browser, and the
/// log-upload consent sheet, which lists every file before anything is sent.
/// </summary>
internal static class AccountDialogs
{
    /// <summary>Prices in yuan for a PC set to mainland China, else in US dollars.</summary>
    static string Currency => RegionInfo.CurrentRegion.TwoLetterISORegionName == "CN" ? "CNY" : "USD";

    static string Price(AccountPlan p) =>
        Currency == "CNY" && p.Cny is { } cny ? "¥" + Trim(cny) : "$" + Trim(p.Usd);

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
        body.Children.Add(WindowChrome.MakeCaption(Loc.T("Account_PlansIntro"), 13));
        var cards = new Grid { ColumnSpacing = 12 };
        body.Children.Add(cards);
        var errorText = WindowChrome.MakeCaption("", 11);
        errorText.Foreground = new SolidColorBrush(WindowChrome.Hex(0xFF9F0A));
        body.Children.Add(errorText);
        var dialog = Dialog(root, Loc.T("Account_ChoosePlan"), body, 520);
        var busy = false;
        List<AccountPlan> plans;
        try { plans = await AccountClient.Plans(); }
        catch (Exception e) { plans = []; errorText.Text = e.Message; }
        foreach (var (p, i) in plans.Select((p, i) => (p, i)))
        {
            cards.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            var card = new StackPanel { Spacing = 8 };
            card.Children.Add(new TextBlock { Text = p.Name, FontSize = 14, FontWeight = Microsoft.UI.Text.FontWeights.SemiBold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
            var price = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 2 };
            price.Children.Add(new TextBlock { Text = Price(p), FontSize = 26, FontWeight = Microsoft.UI.Text.FontWeights.Bold, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
            price.Children.Add(new TextBlock { Text = Loc.T("Account_PerMonth"), FontSize = 13, VerticalAlignment = VerticalAlignment.Bottom, Margin = new Thickness(0, 0, 0, 5), Foreground = new SolidColorBrush(WindowChrome.TextSecondary) });
            card.Children.Add(price);
            foreach (var f in p.Features) card.Children.Add(WindowChrome.MakeCaption("· " + f, 11));
            var current = pane.Current.Plan == p.Id;
            var buy = new Button { Content = Loc.T(current ? "Account_CurrentPlan" : "Account_Buy"), IsEnabled = !current, Style = (Style)Application.Current.Resources["AccentButtonStyle"], Margin = new Thickness(0, 8, 0, 0) };
            buy.Click += async (_, _) =>
            {
                if (busy) return;
                if (!pane.Current.SignedIn) { dialog.Hide(); await pane.SignInFromPlans(); return; }
                busy = true;
                try
                {
                    AccountPane.Open(await AccountClient.CheckoutUrl(p.Id, Currency));
                    pane.SetError(null);
                    _ = pane.WatchPayment();
                }
                catch (Exception e) { errorText.Text = e.Message; }
                busy = false;
            };
            card.Children.Add(buy);
            var tile = new Border
            {
                Padding = new Thickness(16), MinHeight = 170, CornerRadius = new CornerRadius(16),
                Background = new SolidColorBrush(Windows.UI.Color.FromArgb(28, 255, 255, 255)), Child = card
            };
            Grid.SetColumn(tile, i);
            cards.Children.Add(tile);
        }
        await dialog.ShowAsync();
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
