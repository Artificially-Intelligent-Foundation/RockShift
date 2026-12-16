namespace OpenSkydive.CommandBar;

/// <summary>
/// Scripted preview states for parity capture (<c>--show hud|typing|listening|running|steer|stopped|finished|output|failed|tasks</c>).
/// </summary>
public sealed partial class HudModel
{
    public void ApplyPreview(string state, TaskBoard board)
    {
        IsListening = false;
        StartFresh = false;
        Expanded = false;
        Text = "";
        Activity = "";
        transcript.Clear();

        switch (state.Trim().ToLowerInvariant())
        {
            case "typing":
                Phase = HudPhase.Idle;
                Text = "Calculate 128 × 64 in Calculator";
                break;
            case "listening":
                Phase = HudPhase.Idle;
                IsListening = true;
                Text = "Open Calculator and compute 42 times 7";
                ListeningStatus = "Listening in English (United States) · on this PC";
                levels[0] = 0.25; levels[1] = 0.62; levels[2] = 0.88; levels[3] = 0.74; levels[4] = 0.48;
                break;
            case "running":
                Phase = HudPhase.Running;
                Activity = "Click \"5\" in Calculator";
                transcript.Add("Planning…");
                transcript.Add("Observe Calculator");
                transcript.Add("Click \"5\" in Calculator");
                break;
            case "steer":
                Phase = HudPhase.Running;
                Text = "Multiply by 8 instead";
                Activity = "Click \"5\" in Calculator";
                transcript.Add("Planning…");
                transcript.Add("Click \"5\" in Calculator");
                break;
            case "stopped":
                Phase = HudPhase.Idle;
                LastRunId = "preview-run";
                Activity = "Stopped";
                break;
            case "finished":
                Phase = HudPhase.Finished;
                LastRunId = "preview-run";
                Activity = "Done · Calculator displays 8,192";
                transcript.Add("Planning…");
                transcript.Add("Click \"1\" in Calculator");
                transcript.Add("Done · Calculator displays 8,192");
                break;
            case "output":
                Phase = HudPhase.Finished;
                LastRunId = "preview-run";
                Expanded = true;
                Activity = "Done · Calculator displays 8,192";
                transcript.Add("Planning…");
                transcript.Add("Observe Calculator");
                transcript.Add("Click \"128\" in Calculator");
                transcript.Add("Click \"×\" in Calculator");
                transcript.Add("Click \"64\" in Calculator");
                transcript.Add("Done · Calculator displays 8,192");
                break;
            case "failed":
                Phase = HudPhase.Failed;
                Activity = "Calculator window is unavailable";
                transcript.Add("Calculator window is unavailable");
                break;
            case "tasks":
                Phase = HudPhase.Idle;
                board.Step("mcp:claude", "Claude Code", "Click \"Equals\" in Calculator");
                board.Step("mcp:codex", "Codex", "Typing \"Hello\" in Notepad");
                break;
            default:
                Phase = HudPhase.Idle;
                break;
        }
        Notify();
    }
}
