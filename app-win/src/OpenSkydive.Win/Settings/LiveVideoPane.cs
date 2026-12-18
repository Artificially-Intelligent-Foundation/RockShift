using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>The Live video section of Settings &gt; Model, as the macOS LiveVideoSection (LiveVideo.swift).</summary>
internal static class LiveVideoPane
{
    /// <summary>Adds the section to <paramref name="root"/>; the returned action commits its edits into the config.</summary>
    public static Action Add(StackPanel root, ConfigStore config)
    {
        var header = WindowChrome.MakeSectionLabel(Loc.T("Model_LiveSection"));
        header.Margin = new Thickness(14, 19, 0, 4);
        root.Children.Add(header);

        var on = config.LiveOn;
        var needsKey = new TextBlock
        {
            Text = Loc.T("Model_LiveNeedsKey"), FontSize = 11, TextWrapping = TextWrapping.Wrap,
            Foreground = new SolidColorBrush(Microsoft.UI.Colors.Red)
        };
        var keyRow = ModelPane.KeyRow(LiveVideo.Name(config), out var keyBox, () => { });
        // The hint is a row of the card: hidden, its row and the divider above it go too, so the card ends at
        // "Live model" as on macOS (an empty 31 DIP row was left there before).
        var hidden = new List<UIElement>();
        void ShowNeed()
        {
            var v = on && keyBox.Password.Length == 0 && !LiveVideo.HasKey(config) ? Visibility.Visible : Visibility.Collapsed;
            needsKey.Visibility = v;
            foreach (var e in hidden) e.Visibility = v;
        }
        keyBox.PasswordChanged += (_, _) => ShowNeed();
        var liveSwitch = WindowChrome.MakeMacSwitch(on, v => { on = v; ShowNeed(); });
        var modelIdx = Math.Max(0, Array.IndexOf(LiveVideo.Models, config.LiveModel));
        var modelPopup = WindowChrome.MakeMacPopup(LiveVideo.Models, modelIdx, i => modelIdx = i);

        var card = WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Model_LiveSwitch"), liveSwitch),
            WindowChrome.MakeLabeledRow(Loc.T("Model_LiveKey"), keyRow),
            WindowChrome.MakeLabeledRow(Loc.T("Model_LiveModel"), modelPopup),
            needsKey
        ]);
        root.Children.Add(card);
        // MakeGroupedCard wraps each row in a Border after a divider: hide both with the hint. Found through the
        // card's children: needsKey.Parent is not set until the pane is in the visual tree.
        if (card.Child is StackPanel rows)
            for (var i = 0; i < rows.Children.Count; i++)
                if (rows.Children[i] is Border { Child: var c } row && ReferenceEquals(c, needsKey))
                {
                    hidden.Add(row);
                    if (i > 0) hidden.Add(rows.Children[i - 1]);
                }
        ShowNeed();
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Model_LiveNote")));

        return () =>
        {
            if (keyBox.Password.Trim().Length > 0) ModelKeys.Save(LiveVideo.Name(config), keyBox.Password);
            config.LiveOn = on;
            config.LiveModel = LiveVideo.Models[Math.Max(0, modelIdx)];
            // Live is the built-in planner: an "MCP agent only" decider would never run it.
            if (on && config.Decider == "mcp") config.Decider = "local";
        };
    }
}
