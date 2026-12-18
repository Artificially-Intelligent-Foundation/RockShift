namespace OpenSkydive.CommandBar;

/// <summary>
/// The voice key (Left Ctrl) works anywhere: a tap opens the bar and starts voice mode, or ends it and
/// sends the take in progress; a hold talks until the key is released. While the bar's task runs, a tap
/// stops it and reopens the bar listening for a new instruction; a hold still steers it
/// (macOS HUDController.watchVoiceKey).
/// </summary>
public sealed partial class HudWindow
{
    (bool WasVisible, string Draft)? beforeHold;

    void WatchVoiceKey()
    {
        voiceKey.Tapped += () =>
        {
            if (Model.Phase == HudPhase.Running)
            {
                // A correction take in progress is dropped with the run it was meant for.
                if (Model.IsListening) Model.EndVoice(send: false);
                Model.Stop();
                Show(takeKey: true);
                Model.StartVoice(continuous: true);
                return;
            }
            if (Model.IsListening) Model.ToggleListening();
            else { Show(takeKey: true); Model.StartVoice(continuous: true); }
        };
        voiceKey.HoldStarted += () => { if (Model.IsListening) return; beforeHold = (visible, Model.Text); Show(takeKey: true); Model.StartVoice(continuous: false); };
        voiceKey.HoldEnded += () => { if (Model.IsListening) Model.ToggleListening(); };
        voiceKey.HoldAborted += () =>
        {
            if (beforeHold is not { } b) return;
            beforeHold = null;
            if (Model.IsListening) Model.Stop();
            Model.Text = b.Draft;
            if (!b.WasVisible && !Model.IsBusy) Hide();
        };
        voiceKey.Watch(VoiceKeyChoice.LeftControl);
    }
}
