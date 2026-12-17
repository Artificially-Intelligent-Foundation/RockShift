using System.Globalization;
using Windows.Media.SpeechRecognition;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Windows speech recognition languages, as the macOS SpeechLanguage.swift: "" means automatic (follow the input
/// method's language, then the display language); otherwise a BCP-47 tag Windows has a speech pack for.
/// </summary>
public static class SpeechLanguages
{
    public const string Automatic = "";

    public static string Resolve(string picked)
    {
        if (!string.IsNullOrWhiteSpace(picked)) return picked.Trim();
        try
        {
            var tag = Windows.Globalization.Language.CurrentInputMethodLanguageTag;
            if (!string.IsNullOrEmpty(tag) && WindowsSpeechAsr.IsLanguageSupported(tag)) return tag;
        }
        catch { }
        var ui = CultureInfo.CurrentUICulture.Name;
        return WindowsSpeechAsr.IsLanguageSupported(ui) ? ui : "en-US";
    }

    /// <summary>The languages Windows can dictate in on this PC.</summary>
    public static IReadOnlyList<string> Choices()
    {
        try { return [.. SpeechRecognizer.SupportedTopicLanguages.Select(l => l.LanguageTag).Distinct()]; }
        catch { return ["en-US"]; }
    }

    /// <summary>"Chinese (China)" in the app's language.</summary>
    public static string Name(string tag)
    {
        try
        {
            var ui = OpenSkydive.Win.Shell.Loc.CurrentLanguage;
            var prev = CultureInfo.CurrentUICulture;
            CultureInfo.CurrentUICulture = CultureInfo.GetCultureInfo(ui);
            try { return CultureInfo.GetCultureInfo(tag).DisplayName; }
            finally { CultureInfo.CurrentUICulture = prev; }
        }
        catch { return tag; }
    }
}
