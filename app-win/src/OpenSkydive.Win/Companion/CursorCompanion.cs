using Microsoft.UI.Dispatching;
using OpenSkydive.CommandBar;
using Windows.UI;

namespace OpenSkydive.Companion;

/// <summary>
/// Manages on-screen click-through agent cursors: one layered glass mark per active agent,
/// gliding smoothly to each <c>GET /events</c> step point in virtual-screen physical pixels.
/// </summary>
public sealed class CursorCompanion : IDisposable
{
    const double IdleTimeoutSec = 3.5;
    readonly DispatcherQueue dispatcher;
    readonly Dictionary<string, AgentCursorWindow> cursors = new(StringComparer.Ordinal);

    public CursorCompanion(DispatcherQueue dispatcher) => this.dispatcher = dispatcher;

    public void Follow(string id, string agent, ScreenPoint? pointPx, string? caption, double idleTimeoutSec = IdleTimeoutSec)
    {
        if (!cursors.TryGetValue(id, out var cursor))
        {
            var slot = cursors.Count;
            cursor = new AgentCursorWindow(dispatcher, agent, AccentColor(agent), slot, () => cursors.Remove(id));
            cursors[id] = cursor;
        }
        cursor.Follow(agent, pointPx, caption, idleTimeoutSec);
    }

    public void Dismiss(string id, double afterSeconds)
    {
        if (cursors.TryGetValue(id, out var cursor))
            cursor.DismissAfter(afterSeconds);
    }

    public void Preview()
    {
        var (x, y, _) = HudPlacement.ComputePosition(600, 136);
        var midX = x + 300;
        var top = y;
        Follow("preview-claude", "Claude Code", new ScreenPoint(midX - 60, top + 200), null, idleTimeoutSec: 30.0);
        Follow("preview-codex", "Codex", new ScreenPoint(midX + 80, top + 240), null, idleTimeoutSec: 30.0);
    }

    public static Color AccentColor(string agent)
    {
        static Color Rgb(double r, double g, double b) => Color.FromArgb(255, (byte)(r * 255), (byte)(g * 255), (byte)(b * 255));
        return agent.Trim().ToLowerInvariant() switch
        {
            "claude code" => Rgb(0.85, 0.45, 0.32),
            "codex" => Rgb(0.08, 0.62, 0.48),
            "grok" or "grok bot" => Rgb(0.34, 0.39, 0.85),
            "workbuddy" => Rgb(0.16, 0.46, 0.88),
            "doubao" => Rgb(0.07, 0.58, 0.84),
            "deepseek" => Rgb(0.29, 0.36, 0.88),
            "antigravity" => Rgb(0.24, 0.50, 0.92),
            _ => PaletteColor(agent),
        };
    }

    static Color PaletteColor(string agent)
    {
        Color[] palette =
        [
            Color.FromArgb(255, 41, 117, 224),
            Color.FromArgb(255, 143, 82, 209),
            Color.FromArgb(255, 20, 153, 143),
            Color.FromArgb(255, 214, 112, 61),
            Color.FromArgb(255, 199, 71, 117),
            Color.FromArgb(255, 61, 138, 82),
        ];
        var hash = 0;
        foreach (var ch in agent) hash = unchecked(hash * 31 + ch);
        return palette[Math.Abs(hash) % palette.Length];
    }

    public void Dispose()
    {
        foreach (var cursor in cursors.Values) cursor.Dispose();
        cursors.Clear();
    }
}
