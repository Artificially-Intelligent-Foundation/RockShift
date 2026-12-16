using OpenSkydive.Win.Shell;
using Microsoft.UI.Dispatching;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Unified voice input session: uses on-device Windows speech recognition when Windows offers it
/// for the requested language, else falls back to Doubao streaming ASR when credentials are configured.
/// </summary>
public sealed class VoiceInput : IDisposable
{
    readonly DispatcherQueue dispatcher;
    readonly MicCapture mic = new();
    WindowsSpeechAsr? winAsr;
    DoubaoAsr? doubaoAsr;
    DispatcherQueueTimer? silenceTimer;
    DispatcherQueueTimer? finalTimer;
    Action<string?, string?>? onEnd;
    string latest = "";
    DateTime lastChange = DateTime.UtcNow;
    DateTime lastActivity = DateTime.UtcNow;
    bool streamingUtterances;
    int generation;

    public string ActiveEngineLabel { get; private set; } = "";

    public VoiceInput(DispatcherQueue dispatcher) => this.dispatcher = dispatcher;

    public async void Start(
        string languageTag,
        DoubaoAsr.Credentials? doubaoCreds,
        IReadOnlyList<string> vocabulary,
        bool continuous,
        Action<string> onPartial,
        Action<string> onUtterance,
        Action<double> onLevel,
        Action<string?, string?> onEnd)
    {
        Stop();
        this.onEnd = onEnd;
        latest = "";
        streamingUtterances = false;
        lastChange = lastActivity = DateTime.UtcNow;
        var take = ++generation;

        var scripted = Environment.GetEnvironmentVariable("OPENSKYDIVE_VOICE_FILE");
        var useDoubao = doubaoCreds is not null && (!WindowsSpeechAsr.IsLanguageSupported(languageTag) || !string.IsNullOrEmpty(scripted));

        void OnMain(Action body) => dispatcher.TryEnqueue(() => { if (take == generation) body(); });

        if (useDoubao && doubaoCreds is not null)
        {
            ActiveEngineLabel = Loc.T("Voice_ListeningDoubao");
            streamingUtterances = continuous;
            doubaoAsr = new DoubaoAsr(
                doubaoCreds, vocabulary,
                partial => OnMain(() => { latest = partial; lastChange = lastActivity = DateTime.UtcNow; onPartial(partial); }),
                utt => OnMain(() => { latest = ""; lastActivity = DateTime.UtcNow; onPartial(""); onUtterance(utt); }),
                () => OnMain(() => End(null)),
                err => OnMain(() => End(err)));
            var micErr = mic.Start(pcm => doubaoAsr?.AppendPcm(pcm), lvl => OnMain(() => onLevel(lvl)), scripted);
            if (micErr is not null) { End(micErr); return; }
            StartSilenceTimer();
            return;
        }

        if (WindowsSpeechAsr.IsLanguageSupported(languageTag))
        {
            ActiveEngineLabel = Loc.Format("Voice_ListeningIn", LanguageName(languageTag));
            streamingUtterances = continuous;
            winAsr = new WindowsSpeechAsr();
            // Start lightweight mic RMS meter alongside Windows SpeechRecognizer so the waveform stays live.
            _ = mic.Start(_ => { }, lvl => OnMain(() => onLevel(lvl)));
            var err = await winAsr.StartAsync(
                languageTag,
                partial => OnMain(() => { latest = partial; lastChange = lastActivity = DateTime.UtcNow; onPartial(partial); }),
                utt => OnMain(() =>
                {
                    lastActivity = DateTime.UtcNow;
                    if (continuous) { latest = ""; onPartial(""); onUtterance(utt); }
                    else { latest = utt; lastChange = DateTime.UtcNow; onPartial(utt); }
                }),
                () => OnMain(() => End(null)),
                msg => OnMain(() => End(msg)));
            if (take != generation) return;
            if (err is not null) { End(err); return; }
            StartSilenceTimer();
            return;
        }

        End(Loc.Format("Voice_Unavailable", LanguageName(languageTag)));
    }

    static string LanguageName(string tag)
    {
        try { return System.Globalization.CultureInfo.GetCultureInfo(tag).DisplayName; }
        catch { return tag; }
    }

    void StartSilenceTimer()
    {
        silenceTimer = dispatcher.CreateTimer();
        silenceTimer.Interval = TimeSpan.FromMilliseconds(200);
        silenceTimer.Tick += (_, _) =>
        {
            var now = DateTime.UtcNow;
            if (string.IsNullOrEmpty(latest) && (now - lastActivity).TotalSeconds > 45)
                FinishNow();
            else if (!streamingUtterances && !string.IsNullOrEmpty(latest) && (now - lastChange).TotalSeconds > 1.6)
                FinishNow();
        };
        silenceTimer.Start();
    }

    public void FinishNow()
    {
        if (finalTimer is not null) return;
        silenceTimer?.Stop();
        mic.Stop();
        doubaoAsr?.Finish();
        if (winAsr is not null) _ = winAsr.FinishAsync();
        finalTimer = dispatcher.CreateTimer();
        finalTimer.Interval = TimeSpan.FromSeconds(2);
        finalTimer.IsRepeating = false;
        finalTimer.Tick += (_, _) => End(null);
        finalTimer.Start();
    }

    public void Stop()
    {
        onEnd = null;
        End(null);
    }

    void End(string? error)
    {
        silenceTimer?.Stop(); silenceTimer = null;
        finalTimer?.Stop(); finalTimer = null;
        mic.Stop();
        doubaoAsr?.Dispose(); doubaoAsr = null;
        winAsr?.Dispose(); winAsr = null;
        var cb = onEnd;
        onEnd = null;
        cb?.Invoke(error is null ? latest : null, error);
    }

    public void Dispose() => Stop();
}
