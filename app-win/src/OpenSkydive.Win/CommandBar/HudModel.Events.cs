namespace OpenSkydive.CommandBar;

/// <summary>SSE event handling and display-label formatting for <see cref="HudModel"/>.</summary>
public sealed partial class HudModel
{
    async Task FollowEventsAsync(CancellationToken ct)
    {
        await foreach (var ev in client.EventsAsync(ct))
            dispatcher.TryEnqueue(() => HandleEvent(ev));
    }

    void HandleEvent(AgentEvent ev)
    {
        if (ev is AgentEvent.Step step)
        {
            var line = DescribeStep(step.Action, step.App, step.Label);
            var name = DisplayAgent(step.Agent);
            var key = step.AgentId ?? name;
            if (step.RunId is not null && Phase != HudPhase.Running && step.RunId != runId && step.RunId != LastRunId && !endedRuns.Contains(step.RunId))
            {
                foreignRuns.Add(step.RunId);
                if (foreignRuns.Count > 200) foreignRuns.Clear();
            }
            else if (step.RunId is not null && IsMine(step.RunId) && Phase == HudPhase.Running)
            {
                activeAgentId = key;
                Activity = line;
                Note(line);
                Notify();
            }
            StepReceived?.Invoke(key, name, step.Point, line);
            return;
        }

        if (Phase != HudPhase.Running && ev.RunId is not null && ev.RunId != runId && ev.RunId != LastRunId && !endedRuns.Contains(ev.RunId))
        {
            foreignRuns.Add(ev.RunId);
            return;
        }

        switch (ev)
        {
            case AgentEvent.Status st when IsMine(st.RunId) && Phase == HudPhase.Running:
                if (st.State is "stopped" or "error" or "done") { Finish(st.RunId, st.State == "done", st.Message ?? st.State); return; }
                Activity = string.IsNullOrEmpty(st.Message) ? st.State : $"{st.State} · {st.Message}";
                Note(Activity);
                Notify();
                break;
            case AgentEvent.Text tx when IsMine(tx.RunId) && Phase == HudPhase.Running:
                var combined = Activity + tx.Delta;
                Activity = combined.Length > 120 ? combined[^120..] : combined;
                if (streaming && transcript.Count > 0) transcript[^1] += tx.Delta;
                else { transcript.Add(tx.Delta); streaming = true; }
                Notify();
                break;
            case AgentEvent.Final fin when IsMine(fin.RunId):
                Finish(fin.RunId, fin.Ok, fin.Result);
                break;
        }
    }

    bool IsMine(string? run) => run is null || (runId is not null ? run == runId : !endedRuns.Contains(run) && !foreignRuns.Contains(run) && run != LastRunId);

    void Finish(string? run, bool ok, string result)
    {
        if (Phase != HudPhase.Running) return;
        MarkEnded(runId ?? run);
        Phase = ok ? HudPhase.Finished : HudPhase.Failed;
        Activity = string.IsNullOrEmpty(result) ? (ok ? "Done" : "Failed") : result;
        Note(Activity);
        RunEnded?.Invoke(activeAgentId);
        activeAgentId = null;
        Notify();
        if (pendingSteers.Count > 0)
        {
            var rest = string.Join("\n", pendingSteers);
            pendingSteers.Clear();
            Submit(rest);
        }
    }

    public static string DisplayAgent(string? raw)
    {
        var s = (raw ?? "").Trim();
        if (s.Length == 0 || s == "unknown") return "MCP Agent";
        var baseName = s.Split('/')[0].ToLowerInvariant();
        return baseName switch
        {
            "claude-code" or "claude" => "Claude Code",
            "codex" or "codex-cli" => "Codex",
            "grok" or "grok-cli" => "Grok",
            "antigravity" or "agy" => "Antigravity",
            "opencode" => "OpenCode",
            _ => s,
        };
    }

    public static string DescribeStep(string? action, string? app, string? label)
    {
        var verb = string.IsNullOrWhiteSpace(action) ? "Step" : char.ToUpperInvariant(action[0]) + action[1..].Replace('_', ' ');
        var shown = string.IsNullOrWhiteSpace(label) || label.StartsWith("element ", StringComparison.Ordinal) ? null : label;
        return (shown, app) switch
        {
            (null, null) => verb,
            (null, not null) => $"{verb} in {app}",
            (not null, null) when action == "type" => $"Typing \"{shown}\"",
            (not null, not null) when action == "type" => $"Typing \"{shown}\" in {app}",
            (not null, null) => $"{verb} \"{shown}\"",
            (not null, not null) => $"{verb} \"{shown}\" in {app}",
        };
    }
}
