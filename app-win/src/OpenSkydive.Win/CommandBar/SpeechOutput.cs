using System.Speech.Synthesis;
using System.Text.RegularExpressions;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Spoken feedback for command bar replies using Windows' built-in System.Speech synthesizer.
/// Opt-in via Settings &gt; Voice ("Speak replies aloud"). Strips lightweight markdown and caps
/// very long replies; any new run, stop or voice input interrupts playback.
/// </summary>
public sealed class SpeechOutput : IDisposable
{
    public static SpeechOutput Shared { get; } = new();

    const int MaxSpokenLength = 600;
    static readonly Regex CodeFence = new(@"```[\s\S]*?```", RegexOptions.Compiled);
    static readonly Regex MdLink = new(@"\[([^\]]+)\]\([^)]+\)", RegexOptions.Compiled);
    static readonly Regex MdSymbols = new(@"[`*_#>]+", RegexOptions.Compiled);
    static readonly Regex MultiSpace = new(@"\s+", RegexOptions.Compiled);

    readonly object gate = new();
    SpeechSynthesizer? synth;

    public void Speak(string raw, string preferredLanguage, string uiLanguage)
    {
        var text = CleanForSpeech(raw);
        if (text.Length == 0) return;

        lock (gate)
        {
            try
            {
                var s = EnsureSynth();
                if (s is null) return;
                s.SpeakAsyncCancelAll();
                SelectVoice(s, text, preferredLanguage, uiLanguage);
                s.SpeakAsync(text);
            }
            catch { }
        }
    }

    public void Stop()
    {
        lock (gate)
        {
            try { synth?.SpeakAsyncCancelAll(); }
            catch { }
        }
    }

    public static string CleanForSpeech(string raw)
    {
        if (string.IsNullOrWhiteSpace(raw)) return "";
        var s = CodeFence.Replace(raw, " ");
        s = MdLink.Replace(s, "$1");
        s = MdSymbols.Replace(s, " ");
        s = MultiSpace.Replace(s, " ").Trim();
        if (s.Length <= MaxSpokenLength) return s;

        var prefix = s[..MaxSpokenLength];
        var end = prefix.LastIndexOfAny(['。', '.', '!', '！', '?', '？', '\n']);
        return end > MaxSpokenLength / 3 ? prefix[..(end + 1)] : prefix;
    }

    SpeechSynthesizer? EnsureSynth()
    {
        if (synth is not null) return synth;
        try
        {
            var created = new SpeechSynthesizer();
            created.SetOutputToDefaultAudioDevice();
            synth = created;
            return synth;
        }
        catch
        {
            return null;
        }
    }

    static void SelectVoice(SpeechSynthesizer s, string text, string preferredLanguage, string uiLanguage)
    {
        try
        {
            var voices = s.GetInstalledVoices().Where(v => v.Enabled).ToList();
            if (voices.Count == 0) return;

            InstalledVoice? match = null;
            if (ContainsCjk(text))
            {
                var traditional = uiLanguage.Equals("zh-Hant", StringComparison.OrdinalIgnoreCase)
                    || preferredLanguage.Contains("hant", StringComparison.OrdinalIgnoreCase)
                    || preferredLanguage.Contains("tw", StringComparison.OrdinalIgnoreCase)
                    || preferredLanguage.Contains("hk", StringComparison.OrdinalIgnoreCase);
                string[] targets = traditional ? ["zh-TW", "zh-HK", "zh-CN", "zh"] : ["zh-CN", "zh-TW", "zh"];
                match = FindByPrefixes(voices, targets);
            }
            else if (!string.IsNullOrWhiteSpace(preferredLanguage))
            {
                match = FindByPrefixes(voices, [preferredLanguage.Replace('_', '-')]);
            }
            else
            {
                match = FindByPrefixes(voices, ["en-US", "en"]);
            }

            if (match is not null) s.SelectVoice(match.VoiceInfo.Name);
        }
        catch { }
    }

    static InstalledVoice? FindByPrefixes(List<InstalledVoice> voices, string[] prefixes)
    {
        foreach (var p in prefixes)
        {
            var hit = voices.FirstOrDefault(v => v.VoiceInfo.Culture.Name.StartsWith(p, StringComparison.OrdinalIgnoreCase));
            if (hit is not null) return hit;
        }
        return null;
    }

    static bool ContainsCjk(string text)
    {
        foreach (var ch in text)
        {
            if (ch is (>= '\u4E00' and <= '\u9FFF') or (>= '\u3400' and <= '\u4DBF')) return true;
        }
        return false;
    }

    public void Dispose()
    {
        lock (gate)
        {
            try
            {
                synth?.SpeakAsyncCancelAll();
                synth?.Dispose();
            }
            catch { }
            synth = null;
        }
    }
}
