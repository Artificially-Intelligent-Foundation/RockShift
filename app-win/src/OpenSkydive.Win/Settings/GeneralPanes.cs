using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Design.Controls;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// Builds the General, Shortcuts, and Voice settings panes using macOS-style 37pt grouped rows,
/// inset dividers, neutral TogglePillSwitch controls, and footers below each group (B3-B8).
/// </summary>
internal static class GeneralPanes
{
    public static UIElement BuildGeneral(Action openSupport, Action<double> applyScale)
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 4 };

        // App section
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_AppSection")));
        var startupToggle = new TogglePillSwitch(prefs.StartAtLogin || StartupRegistrar.IsEnabled(), on =>
        {
            prefs.StartAtLogin = on;
            StartupRegistrar.Apply(on);
            prefs.Save();
        });

        var langCombo = new ComboBox { Width = 170 };
        var langs = new (string Code, string Label)[]
        {
            ("", Loc.T("Lang_System")),
            ("en-US", "English"),
            ("zh-Hans", "简体中文"),
            ("zh-Hant", "繁體中文")
        };
        foreach (var l in langs) langCombo.Items.Add(l.Label);
        langCombo.SelectedIndex = Math.Max(0, Array.FindIndex(langs, l => l.Code == prefs.Language));
        var relaunchNote = WindowChrome.MakeGroupFooter(Loc.T("General_LanguageNote"));
        langCombo.SelectionChanged += (_, _) =>
        {
            if (langCombo.SelectedIndex < 0) return;
            prefs.Language = langs[langCombo.SelectedIndex].Code;
            prefs.Save();
            relaunchNote.Text = Loc.T("General_LanguageRelaunch");
        };

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("General_StartAtLogin"), startupToggle),
            WindowChrome.MakeLabeledRow(Loc.T("General_Language"), langCombo)
        ]));
        root.Children.Add(relaunchNote);

        // While it works section
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_BehaviorSection")));
        var focusToggle = new TogglePillSwitch(prefs.KeepFocusInHud, on =>
        {
            prefs.KeepFocusInHud = on;
            prefs.Save();
        });

        var pctText = new TextBlock
        {
            Text = $"{Math.Round(prefs.HudScale * 100)}%",
            Width = 42,
            FontSize = 13,
            TextAlignment = TextAlignment.Right,
            VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary)
        };
        var slider = new Slider { Minimum = 0.7, Maximum = 1.6, StepFrequency = 0.1, Value = prefs.HudScale, Width = 180 };
        slider.ValueChanged += (_, e) =>
        {
            var clamped = AppPrefs.ClampScale(e.NewValue);
            pctText.Text = $"{Math.Round(clamped * 100)}%";
            prefs.HudScale = clamped;
            prefs.Save();
            applyScale(clamped);
        };
        var scaleRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        scaleRow.Children.Add(slider);
        scaleRow.Children.Add(pctText);

        var mouseSlider = new Slider { Minimum = 0.5, Maximum = 2.0, Value = 1.0, Width = 180, IsEnabled = false };

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("General_KeepFocus"), focusToggle),
            WindowChrome.MakeLabeledRow(Loc.T("General_BarSize"), scaleRow),
            WindowChrome.MakeLabeledRow(Loc.T("General_MouseSpeed"), mouseSlider)
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("General_MouseSpeedNote")));

        // Help section
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_HelpSection")));
        var supportBtn = new Button { Content = Loc.T("Menu_ContactSupport") };
        supportBtn.Click += (_, _) => openSupport();
        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("General_HelpPrompt"), supportBtn)
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("General_HelpDetail")));

        return root;
    }

    public static UIElement BuildShortcuts()
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 4 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Shortcuts_Section")));

        var launcherCap = WindowChrome.MakeKeycap(prefs.LauncherHotkey);
        var stopCap = WindowChrome.MakeKeycap(prefs.StopHotkey);

        var voiceCombo = new ComboBox { Width = 160 };
        string[] voiceKeys = ["LeftCtrl", "RightAlt", "Off"];
        foreach (var k in voiceKeys) voiceCombo.Items.Add(k);
        voiceCombo.SelectedIndex = Math.Max(0, Array.IndexOf(voiceKeys, prefs.VoiceKey));
        voiceCombo.SelectionChanged += (_, _) =>
        {
            if (voiceCombo.SelectedIndex < 0) return;
            prefs.VoiceKey = voiceKeys[voiceCombo.SelectedIndex];
            prefs.Save();
        };

        var resetBtn = new Button { Content = Loc.T("Shortcuts_RestoreDefaults") };
        resetBtn.Click += (_, _) =>
        {
            prefs.RestoreDefaultShortcuts();
            ((TextBlock)launcherCap.Child).Text = prefs.LauncherHotkey;
            ((TextBlock)stopCap.Child).Text = prefs.StopHotkey;
            voiceCombo.SelectedIndex = 0;
        };

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Launcher"), launcherCap),
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Stop"), stopCap),
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_VoiceKey"), voiceCombo),
            resetBtn
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Shortcuts_VoiceKeyDetail")));
        return root;
    }

    public static UIElement BuildVoice()
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 4 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Voice_Section")));

        var engineCombo = new ComboBox { Width = 190 };
        string[] engines = ["windows", "doubao"];
        engineCombo.Items.Add(Loc.T("Voice_EngineWindows"));
        engineCombo.Items.Add(Loc.T("Voice_EngineDoubao"));
        engineCombo.SelectedIndex = prefs.SpeechEngine == "doubao" ? 1 : 0;
        engineCombo.SelectionChanged += (_, _) =>
        {
            prefs.SpeechEngine = engines[Math.Max(0, engineCombo.SelectedIndex)];
            prefs.Save();
        };

        var langBox = new TextBox { Text = prefs.SpeechLanguage, PlaceholderText = Loc.T("Lang_System"), Width = 190 };
        langBox.TextChanged += (_, _) => { prefs.SpeechLanguage = langBox.Text.Trim(); prefs.Save(); };

        var rewriteToggle = new TogglePillSwitch(prefs.VoiceRewrite, on =>
        {
            prefs.VoiceRewrite = on;
            prefs.Save();
        });

        var vocabStack = new StackPanel { Spacing = 6 };
        vocabStack.Children.Add(new TextBlock { Text = Loc.T("Voice_Vocabulary"), FontSize = 13, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        var vocabBox = new TextBox
        {
            Text = prefs.Vocabulary,
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            Height = 76,
            PlaceholderText = Loc.T("Voice_VocabPlaceholder")
        };
        vocabBox.TextChanged += (_, _) => { prefs.Vocabulary = vocabBox.Text; prefs.Save(); };
        vocabStack.Children.Add(vocabBox);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Engine"), engineCombo),
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Language"), langBox),
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Rewrite"), rewriteToggle),
            vocabStack
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Voice_RewriteDetail")));
        return root;
    }
}
