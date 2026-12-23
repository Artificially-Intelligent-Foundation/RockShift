using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.UI.Xaml;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using OpenSkydive.Design;
using Windows.UI;

namespace OpenSkydive.Companion;

/// <summary>
/// The on-screen agent cursor glyph as a XAML element (AgentCursorRenderer.DipWidth x DipHeight, tip at TipDipX, TipDipY), for in-window pictures of
/// it such as the onboarding demo; drawn by <see cref="AgentCursorRenderer"/>, so it matches the companion.
/// </summary>
internal static class AgentCursorImage
{
    /// <summary>Rendered at 2x so it stays sharp up to 200 % scaling; follows the system theme like the companion.</summary>
    public static FrameworkElement Create(string agent)
    {
        var tint = CursorTint.PreferredFor(agent);
        var dark = DesignTheme.IsDark;
        var source = new CanvasImageSource(CanvasDevice.GetSharedDevice(),
            AgentCursorRenderer.DipWidth, AgentCursorRenderer.DipHeight, 192f);
        using (var ds = source.CreateDrawingSession(Color.FromArgb(0, 0, 0, 0)))
            AgentCursorRenderer.Draw(ds, agent, tint, dark);
        return new Image
        {
            Source = source,
            Width = AgentCursorRenderer.DipWidth,
            Height = AgentCursorRenderer.DipHeight,
            Stretch = Microsoft.UI.Xaml.Media.Stretch.Fill,
            IsHitTestVisible = false,
        };
    }
}
