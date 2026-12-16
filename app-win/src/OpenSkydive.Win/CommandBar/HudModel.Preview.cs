using OpenSkydive.Win.Shell;
namespace OpenSkydive.CommandBar;

/// <summary>
/// Scripted preview states for parity capture (<c>--show hud|typing|listening|running|steer|stopped|finished|output|failed|tasks</c>),
/// matching the macOS app's <c>HUDModel+Preview.swift</c> copy word for word.
/// </summary>
public sealed partial class HudModel
{
    public void ApplyPreview(string state, TaskBoard board)
    {
        IsListening = false;
        StartFresh = false;
        Expanded = false;
        LastRunId = null;
        Text = "";
        Activity = "";
        transcript.Clear();
        board.Clear();

        const string task = "Open Calculator and add 12 and 44";
        switch (state.Trim().ToLowerInvariant())
        {
            case "typing":
                Phase = HudPhase.Idle;
                Text = task;
                break;
            case "listening":
                Phase = HudPhase.Idle;
                IsListening = true;
                Text = task;
                ListeningStatus = Loc.Format("Voice_ListeningIn", "English (United States)");
                levels[0] = 0.35; levels[1] = 0.80; levels[2] = 0.55; levels[3] = 0.95; levels[4] = 0.45;
                break;
            case "running":
                Phase = HudPhase.Running;
                Activity = "Clicking \u201C+\u201D in Calculator";
                transcript.Add(Loc.T("Bar_Planning"));
                transcript.Add(Activity);
                break;
            case "steer":
                Phase = HudPhase.Running;
                Text = "Also add 7";
                Activity = "Clicking \u201C+\u201D in Calculator";
                transcript.Add(Loc.T("Bar_Planning"));
                transcript.Add(Activity);
                break;
            case "stopped":
                Phase = HudPhase.Idle;
                LastRunId = "preview-run";
                transcript.Add(Loc.T("Bar_Planning"));
                transcript.Add(Loc.T("Bar_Stopped"));
                break;
            case "finished":
            case "output":
                Phase = HudPhase.Finished;
                LastRunId = "preview-run";
                Expanded = state.Equals("output", StringComparison.OrdinalIgnoreCase);
                Activity = "12 + 44 = 56";
                transcript.Add(Loc.T("Bar_Planning"));
                transcript.Add("Clicking \u201C+\u201D in Calculator");
                transcript.Add("12 + 44 = 56");
                break;
            case "failed":
                Phase = HudPhase.Failed;
                Activity = Loc.T("Voice_DoubaoNeedsKeys");
                transcript.Add(Activity);
                break;
            case "tasks":
                Phase = HudPhase.Idle;
                board.Step("mcp:claude-code", "Claude Code", "Typing \u201CMilk, eggs, oats\u201D in Notes");
                board.Step("mcp:codex", "Codex", "Click \u201C+\u201D in Calculator");
                break;
            default:
                Phase = HudPhase.Idle;
                break;
        }
        Notify();
        LevelsChanged?.Invoke();
    }
}
