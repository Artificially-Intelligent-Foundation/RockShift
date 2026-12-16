using Windows.Globalization;
using Windows.Media.SpeechRecognition;

namespace OpenSkydive.CommandBar;

/// <summary>
/// On-device Windows speech recognition via <see cref="SpeechRecognizer"/> when Windows has
/// the requested language pack installed.
/// </summary>
public sealed class WindowsSpeechAsr : IDisposable
{
    SpeechRecognizer? recognizer;
    bool stopped;

    public static bool IsLanguageSupported(string bcp47)
    {
        try
        {
            foreach (var lang in SpeechRecognizer.SupportedTopicLanguages)
                if (lang.LanguageTag.StartsWith(bcp47, StringComparison.OrdinalIgnoreCase)
                    || bcp47.StartsWith(lang.LanguageTag, StringComparison.OrdinalIgnoreCase))
                    return true;
        }
        catch { }
        return false;
    }

    public async Task<string?> StartAsync(string bcp47, Action<string> onPartial, Action<string> onUtterance, Action onFinished, Action<string> onError)
    {
        try
        {
            var lang = new Language(bcp47);
            recognizer = new SpeechRecognizer(lang);
            recognizer.Constraints.Add(new SpeechRecognitionTopicConstraint(SpeechRecognitionScenario.Dictation, "dictation"));
            var compile = await recognizer.CompileConstraintsAsync();
            if (compile.Status != SpeechRecognitionResultStatus.Success)
                return $"Windows speech constraint compile failed: {compile.Status}";

            recognizer.HypothesisGenerated += (_, args) =>
            {
                if (!stopped && !string.IsNullOrWhiteSpace(args.Hypothesis.Text))
                    onPartial(args.Hypothesis.Text);
            };
            recognizer.ContinuousRecognitionSession.ResultGenerated += (_, args) =>
            {
                if (!stopped && !string.IsNullOrWhiteSpace(args.Result.Text))
                    onUtterance(args.Result.Text);
            };
            recognizer.ContinuousRecognitionSession.Completed += (_, args) =>
            {
                if (stopped) return;
                if (args.Status is SpeechRecognitionResultStatus.Success or SpeechRecognitionResultStatus.TimeoutExceeded)
                    onFinished();
                else
                    onError($"Windows speech ended: {args.Status}");
            };
            await recognizer.ContinuousRecognitionSession.StartAsync(SpeechContinuousRecognitionMode.Default);
            return null;
        }
        catch (Exception ex)
        {
            return $"Windows speech unavailable: {ex.Message}";
        }
    }

    public async Task FinishAsync()
    {
        if (recognizer is null || stopped) return;
        try { await recognizer.ContinuousRecognitionSession.StopAsync(); } catch { }
    }

    public void Cancel()
    {
        stopped = true;
        if (recognizer is null) return;
        try { _ = recognizer.ContinuousRecognitionSession.CancelAsync(); } catch { }
        recognizer.Dispose();
        recognizer = null;
    }

    public void Dispose() => Cancel();
}
