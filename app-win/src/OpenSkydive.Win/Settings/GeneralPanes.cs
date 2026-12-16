using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// Builds the General, Shortcuts, and Voice settings panes using macOS-parity neutral switches,
/// borderless popup buttons, ticked grey sliders, and verbatim hints (W3, W5).
/// </summary>
internal static class GeneralPanes
{
    public static UIElement BuildGeneral(Action openSupport, Action<double> applyScale)
    {
        var prefs = AppPrefs.Shared;
        var root = new StackPanel { Spacing = 4 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_AppSection")));
        var startupSwitch = WindowChrome.MakeMacSwitch(prefs.StartAtLogin || StartupRegistrar.IsEnabled(), on =>
        {
            prefs.StartAtLogin = on;
            StartupRegistrar.Apply(on);
            prefs.Save();
        });

        string[] langCodes = ["", "en-US", "zh-Hans", "zh-Hant"];
        string[] langLabels = [Loc.T("Lang_System"), "English", "简体中文", "繁體中文"];
        var relaunchNote = WindowChrome.MakeGroupFooter(Loc.T("General_LanguageNote"));
        var langPopup = WindowChrome.MakeMacPopup(langLabels, Math.Max(0, Array.IndexOf(langCodes, prefs.Language)), i =>
        {
            prefs.Language = langCodes[i];
            prefs.Save();
            relaunchNote.Text = Loc.T("General_LanguageRelaunch");
        });

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("General_StartAtLogin"), startupSwitch),
            WindowChrome.MakeLabeledRow(Loc.T("General_Language"), langPopup)
        ]));
        root.Children.Add(relaunchNote);

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_BehaviorSection")));
        var focusSwitch = WindowChrome.MakeMacSwitch(prefs.KeepFocusInHud, on =>
        {
            prefs.KeepFocusInHud = on;
            prefs.Save();
        });

        var pctText = new TextBlock
        {
            Text = $"{Math.Round(prefs.HudScale * 100)}%",
            Width = 40,
            FontSize = 13,
            TextAlignment = TextAlignment.Right,
            VerticalAlignment = VerticalAlignment.Center,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary)
        };
        var slider = WindowChrome.MakeMacSlider(0.7, 1.6, 0.1, prefs.HudScale, enabled: true, v =>
        {
            var clamped = AppPrefs.ClampScale(v);
            pctText.Text = $"{Math.Round(clamped * 100)}%";
            prefs.HudScale = clamped;
            prefs.Save();
            applyScale(clamped);
        });
        var scaleRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        scaleRow.Children.Add(slider);
        scaleRow.Children.Add(pctText);

        var mouseSlider = WindowChrome.MakeMacSlider(0.5, 2.0, 0.15, 1.0, enabled: false, null);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("General_KeepFocus"), focusSwitch),
            WindowChrome.MakeLabeledRow(Loc.T("General_BarSize"), scaleRow, Loc.T("General_BarSizeHint")),
            WindowChrome.MakeLabeledRow(Loc.T("General_MouseSpeed"), mouseSlider)
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("General_MouseSpeedNote")));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("General_HelpSection")));
        var supportBtn = new Button { Content = Loc.T("Menu_ContactSupport"), UseSystemFocusVisuals = false };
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
        string[] voiceKeys = ["LeftCtrl", "RightAlt", "Off"];
        var voicePopup = WindowChrome.MakeMacPopup(voiceKeys, Math.Max(0, Array.IndexOf(voiceKeys, prefs.VoiceKey)), i =>
        {
            prefs.VoiceKey = voiceKeys[i];
            prefs.Save();
        });

        var resetBtn = new Button { Content = Loc.T("Shortcuts_RestoreDefaults"), UseSystemFocusVisuals = false };
        resetBtn.Click += (_, _) =>
        {
            prefs.RestoreDefaultShortcuts();
            ((TextBlock)launcherCap.Child).Text = prefs.LauncherHotkey;
            ((TextBlock)stopCap.Child).Text = prefs.StopHotkey;
        };

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Launcher"), launcherCap),
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_Stop"), stopCap),
            WindowChrome.MakeLabeledRow(Loc.T("Shortcuts_VoiceKey"), voicePopup),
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

        string[] engineCodes = ["windows", "doubao"];
        string[] engineLabels = [Loc.T("Voice_EngineWindows"), Loc.T("Voice_EngineDoubao")];
        var enginePopup = WindowChrome.MakeMacPopup(engineLabels, prefs.SpeechEngine == "doubao" ? 1 : 0, i =>
        {
            prefs.SpeechEngine = engineCodes[i];
            prefs.Save();
        });

        var langBox = WindowChrome.MakeMacTextField(prefs.SpeechLanguage, Loc.T("Lang_System"), 190);
        langBox.TextChanged += (_, _) => { prefs.SpeechLanguage = langBox.Text.Trim(); prefs.Save(); };

        var rewriteSwitch = WindowChrome.MakeMacSwitch(prefs.VoiceRewrite, on =>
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
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Engine"), enginePopup),
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Language"), langBox),
            WindowChrome.MakeLabeledRow(Loc.T("Voice_Rewrite"), rewriteSwitch),
            vocabStack
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Voice_RewriteDetail")));
        return root;
    }
}
