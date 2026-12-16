using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// Builds the General, Shortcuts, and Voice settings panes.
/// </summary>
internal static class GeneralPanes
{
    public static UIElement BuildGeneral(Action openSupport, Action<double> applyScale)
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 8 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_AppSection")));
        var appStack = new StackPanel { Spacing = 14 };

        var startupToggle = new ToggleSwitch { IsOn = prefs.StartAtLogin || StartupRegistrar.IsEnabled(), OnContent = "", OffContent = "" };
        startupToggle.Toggled += (_, _) =>
        {
            prefs.StartAtLogin = startupToggle.IsOn;
            StartupRegistrar.Apply(startupToggle.IsOn);
            prefs.Save();
        };
        appStack.Children.Add(WindowChrome.MakeLabeledRow(
            Loc.T("General_StartAtLogin"), startupToggle, Loc.T("General_StartAtLoginDetail")));

        var langCombo = new ComboBox { Width = 200 };
        var langs = new (string Code, string Label)[]
        {
            ("", Loc.T("Lang_System")),
            ("en-US", "English"),
            ("zh-Hans", "简体中文"),
            ("zh-Hant", "繁體中文")
        };
        foreach (var l in langs) langCombo.Items.Add(l.Label);
        langCombo.SelectedIndex = Math.Max(0, Array.FindIndex(langs, l => l.Code == prefs.Language));
        var relaunchNote = WindowChrome.MakeCaption(Loc.T("General_LanguageNote"));
        langCombo.SelectionChanged += (_, _) =>
        {
            if (langCombo.SelectedIndex < 0) return;
            prefs.Language = langs[langCombo.SelectedIndex].Code;
            prefs.Save();
            relaunchNote.Text = Loc.T("General_LanguageRelaunch");
        };
        appStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("General_Language"), langCombo));
        appStack.Children.Add(relaunchNote);
        root.Children.Add(WindowChrome.MakeCard(appStack));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_BehaviorSection")));
        var workStack = new StackPanel { Spacing = 14 };

        var focusToggle = new ToggleSwitch { IsOn = prefs.KeepFocusInHud, OnContent = "", OffContent = "" };
        focusToggle.Toggled += (_, _) => { prefs.KeepFocusInHud = focusToggle.IsOn; prefs.Save(); };
        workStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("General_KeepFocus"), focusToggle));

        var pctText = new TextBlock
        {
            Text = $"{Math.Round(prefs.HudScale * 100)}%",
            Width = 48,
            TextAlignment = TextAlignment.Right,
            VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(WindowChrome.TextPrimary)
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
        workStack.Children.Add(WindowChrome.MakeLabeledRow(
            Loc.T("General_BarSize"), scaleRow, Loc.T("General_BarSizeDetail")));
        root.Children.Add(WindowChrome.MakeCard(workStack));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_HelpSection")));
        var supportBtn = new Button { Content = Loc.T("Menu_ContactSupport") };
        supportBtn.Click += (_, _) => openSupport();
        root.Children.Add(WindowChrome.MakeCard(WindowChrome.MakeLabeledRow(
            Loc.T("General_HelpPrompt"), supportBtn, Loc.T("General_HelpDetail"))));

        return root;
    }

    public static UIElement BuildShortcuts()
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 8 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Shortcuts_Section")));
        var cardStack = new StackPanel { Spacing = 14 };

        var launcherBox = new TextBox { Text = prefs.LauncherHotkey, Width = 180 };
        launcherBox.TextChanged += (_, _) => { prefs.LauncherHotkey = launcherBox.Text.Trim(); prefs.Save(); };
        cardStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Launcher"), launcherBox));

        var stopBox = new TextBox { Text = prefs.StopHotkey, Width = 180 };
        stopBox.TextChanged += (_, _) => { prefs.StopHotkey = stopBox.Text.Trim(); prefs.Save(); };
        cardStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Stop"), stopBox));

        var voiceCombo = new ComboBox { Width = 180 };
        string[] voiceKeys = ["LeftCtrl", "RightAlt", "Off"];
        foreach (var k in voiceKeys) voiceCombo.Items.Add(k);
        voiceCombo.SelectedIndex = Math.Max(0, Array.IndexOf(voiceKeys, prefs.VoiceKey));
        voiceCombo.SelectionChanged += (_, _) =>
        {
            if (voiceCombo.SelectedIndex < 0) return;
            prefs.VoiceKey = voiceKeys[voiceCombo.SelectedIndex];
            prefs.Save();
        };
        cardStack.Children.Add(WindowChrome.MakeLabeledRow(
            Loc.T("Shortcuts_VoiceKey"), voiceCombo, Loc.T("Shortcuts_VoiceKeyDetail")));

        var resetBtn = new Button { Content = Loc.T("Shortcuts_RestoreDefaults") };
        resetBtn.Click += (_, _) =>
        {
            prefs.RestoreDefaultShortcuts();
            launcherBox.Text = prefs.LauncherHotkey;
            stopBox.Text = prefs.StopHotkey;
            voiceCombo.SelectedIndex = 0;
        };
        cardStack.Children.Add(resetBtn);
        root.Children.Add(WindowChrome.MakeCard(cardStack));
        return root;
    }

    public static UIElement BuildVoice()
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 8 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Voice_Section")));
        var stack = new StackPanel { Spacing = 14 };

        var engineCombo = new ComboBox { Width = 200 };
        string[] engines = ["windows", "doubao"];
        engineCombo.Items.Add(Loc.T("Voice_EngineWindows"));
        engineCombo.Items.Add(Loc.T("Voice_EngineDoubao"));
        engineCombo.SelectedIndex = prefs.SpeechEngine == "doubao" ? 1 : 0;
        engineCombo.SelectionChanged += (_, _) =>
        {
            prefs.SpeechEngine = engines[Math.Max(0, engineCombo.SelectedIndex)];
            prefs.Save();
        };
        stack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Voice_Engine"), engineCombo));

        var langBox = new TextBox { Text = prefs.SpeechLanguage, PlaceholderText = Loc.T("Lang_System"), Width = 200 };
        langBox.TextChanged += (_, _) => { prefs.SpeechLanguage = langBox.Text.Trim(); prefs.Save(); };
        stack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Voice_Language"), langBox));

        var rewriteToggle = new ToggleSwitch { IsOn = prefs.VoiceRewrite, OnContent = "", OffContent = "" };
        rewriteToggle.Toggled += (_, _) => { prefs.VoiceRewrite = rewriteToggle.IsOn; prefs.Save(); };
        stack.Children.Add(WindowChrome.MakeLabeledRow(
            Loc.T("Voice_Rewrite"), rewriteToggle, Loc.T("Voice_RewriteDetail")));

        var vocabBox = new TextBox
        {
            Text = prefs.Vocabulary,
            AcceptsReturn = true,
            TextWrapping = TextWrapping.Wrap,
            Height = 84,
            PlaceholderText = Loc.T("Voice_VocabPlaceholder")
        };
        vocabBox.TextChanged += (_, _) => { prefs.Vocabulary = vocabBox.Text; prefs.Save(); };
        stack.Children.Add(new TextBlock { Text = Loc.T("Voice_Vocabulary"), FontSize = 14, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        stack.Children.Add(vocabBox);

        root.Children.Add(WindowChrome.MakeCard(stack));
        return root;
    }
}
