using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>The Live video section of Settings &gt; Model, as the macOS LiveVideoSection (LiveVideo.swift). Signed in
/// with a plan that includes Mars-Live, the Live model picker offers "Mars-Live 1.0 · Cloud" first; picked, it needs
/// no key, so the key row and its hint go, and the switch and footer drop the own-key wording.</summary>
internal static class LiveVideoPane
{
    /// <summary>Adds the section to <paramref name="root"/>; the returned action commits its edits into the config.</summary>
    public static Action Add(StackPanel root, ConfigStore config)
    {
        var header = WindowChrome.MakeSectionLabel(Loc.T("Model_LiveSection"));
        header.Margin = new Thickness(14, 19, 0, 4);
        root.Children.Add(header);
        var body = new StackPanel();
        root.Children.Add(body);

        var on = config.LiveOn;
        var model = config.LiveModel;
        var hostedName = AccountClient.Last?.Live;
        // Signed in with Mars-Live and no own Live provider yet: the picker starts on Mars-Live.
        if (hostedName != null && !on && LiveVideo.Provider(config) == null) model = LiveVideo.Hosted;
        var keyBox = new PasswordBox();

        void Build()
        {
            body.Children.Clear();
            var hosted = model == LiveVideo.Hosted;
            string[] values = hostedName != null || hosted ? [LiveVideo.Hosted, .. LiveVideo.Models] : LiveVideo.Models;
            var labels = values.Select(v => v == LiveVideo.Hosted ? $"{hostedName ?? LiveVideo.HostedFallbackName} · {Loc.T("Model_LiveCloud")}" : v).ToArray();
            var hint = new TextBlock
            {
                Text = Loc.T(hosted ? "Model_LiveNeedsPlan" : "Model_LiveNeedsKey"), FontSize = 11, TextWrapping = TextWrapping.Wrap,
                Foreground = new SolidColorBrush(Microsoft.UI.Colors.Red)
            };
            var password = keyBox.Password;
            var keyRow = ModelPane.KeyRow(LiveVideo.Name(config), out keyBox, () => { });
            keyBox.Password = password;
            // The hint is a row of the card: hidden, its row and the divider above it go too, so the card ends at
            // "Live model" as on macOS.
            var hidden = new List<UIElement>();
            void ShowNeed()
            {
                var need = hosted ? hostedName == null : on && keyBox.Password.Length == 0 && !LiveVideo.HasKey(config);
                var v = need ? Visibility.Visible : Visibility.Collapsed;
                hint.Visibility = v;
                foreach (var e in hidden) e.Visibility = v;
            }
            keyBox.PasswordChanged += (_, _) => ShowNeed();
            var liveSwitch = WindowChrome.MakeMacSwitch(on, v => { on = v; ShowNeed(); });
            var modelPopup = WindowChrome.MakeMacPopup(labels, Math.Max(0, Array.IndexOf(values, model)), i =>
            {
                var picked = values[Math.Max(0, i)];
                var rebuild = (picked == LiveVideo.Hosted) != hosted;
                model = picked;
                if (rebuild) body.DispatcherQueue.TryEnqueue(Build);
            });
            List<UIElement> rows = [WindowChrome.MakeLabeledRow(Loc.T(hosted ? "Model_LiveSwitchHosted" : "Model_LiveSwitch"), liveSwitch)];
            if (!hosted) rows.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_LiveKey"), keyRow));
            rows.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_LiveModel"), modelPopup));
            rows.Add(hint);
            var card = WindowChrome.MakeGroupedCard([.. rows]);
            body.Children.Add(card);
            // MakeGroupedCard wraps each row in a Border after a divider: hide both with the hint. Found through the
            // card's children: hint.Parent is not set until the pane is in the visual tree.
            if (card.Child is StackPanel cardRows)
                for (var i = 0; i < cardRows.Children.Count; i++)
                    if (cardRows.Children[i] is Border { Child: var c } row && ReferenceEquals(c, hint))
                    {
                        hidden.Add(row);
                        if (i > 0) hidden.Add(cardRows.Children[i - 1]);
                    }
            ShowNeed();
            body.Children.Add(WindowChrome.MakeGroupFooter(Loc.T(hosted ? "Model_LiveNoteHosted" : "Model_LiveNote")));
        }

        Build();
        // The pane may open before any account call answered: read it once and rebuild if Mars-Live came or went.
        _ = Task.Run(async () =>
        {
            AccountStatus? status = null;
            try { status = await AccountClient.Status(); } catch { return; }
            if (status.Live == hostedName) return;
            body.DispatcherQueue.TryEnqueue(() =>
            {
                hostedName = status.Live;
                if (hostedName != null && !on && LiveVideo.Provider(config) == null) model = LiveVideo.Hosted;
                Build();
            });
        });

        return () =>
        {
            if (model != LiveVideo.Hosted && keyBox.Password.Trim().Length > 0) ModelKeys.Save(LiveVideo.Name(config), keyBox.Password);
            config.LiveOn = on;
            config.LiveModel = model;
            // Live is the built-in planner: an "MCP agent only" decider would never run it.
            if (on && config.Decider == "mcp") config.Decider = "local";
        };
    }
}
