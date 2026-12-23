using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Microsoft.UI.Xaml.Shapes;
using OpenSkydive.Companion;
using OpenSkydive.Win.Shell;
using Windows.Foundation;
using Windows.UI;

namespace OpenSkydive.Win.Onboarding;

/// <summary>
/// Pieces the onboarding demos share, ported from OnboardingDemoParts.swift and OnboardingStyle.swift:
/// the easing helpers, the agent's companion pointer with its capsule name tag, and the small command bar.
/// </summary>
internal static class DemoParts
{
    public static readonly Color Ember = WindowChrome.Hex(0xFD6C26);
    public static readonly Color Flame = WindowChrome.Hex(0xFD3717);

    /// Smoothstep from 0 at <paramref name="a"/> to 1 at <paramref name="b"/> (OnboardingStyle.swift ramp).
    public static double Ramp(double t, double a, double b)
    {
        var x = Math.Clamp((t - a) / (b - a), 0, 1);
        return x * x * (3 - 2 * x);
    }

    /// A point that eases from key to key; keys are (time, point) with ascending times.
    public static Point Track(double t, (double T, Point P)[] keys)
    {
        var prev = keys[0];
        foreach (var key in keys.Skip(1))
        {
            if (t < key.T)
            {
                var k = Ramp(t, prev.T, key.T);
                return new Point(prev.P.X + (key.P.X - prev.P.X) * k, prev.P.Y + (key.P.Y - prev.P.Y) * k);
            }
            prev = key;
        }
        return prev.P;
    }

    /// The agent's pointer exactly as the on-screen companion draws it (AgentCursorRenderer, from
    /// AgentCursorGlyph.swift): the rounded accent pointer with its soft aura and the capsule name tag, never the
    /// system arrow. The tip is the element's (0, 0).
    public static Canvas MakeAgentPointer(string agent = "OpenSkydive")
    {
        var canvas = new Canvas { Width = 200, Height = 52, IsHitTestVisible = false };
        var glyph = AgentCursorImage.Create(agent);
        Canvas.SetLeft(glyph, -AgentCursorRenderer.TipDipX);
        Canvas.SetTop(glyph, -AgentCursorRenderer.TipDipY);
        canvas.Children.Add(glyph);
        return canvas;
    }

    /// <summary>The system arrow, for the user's own pointer in the demos (NSCursor.arrow on macOS).</summary>
    public static Polygon MakeArrow(Color fill, Color stroke) => new()
    {
        Fill = new SolidColorBrush(fill),
        Stroke = new SolidColorBrush(stroke),
        StrokeThickness = 1.4,
        Points =
        {
            new Point(0, 0), new Point(0, 18), new Point(4.8, 13.8), new Point(8.5, 20.5),
            new Point(11.2, 19.2), new Point(7.6, 12.6), new Point(13.5, 12.6)
        }
    };

    /// The app icon as the command bar's brand badge (BrandBadge in Glass.swift); an ember dot when it is missing.
    public static FrameworkElement MakeBrandBadge(double size)
    {
        var path = System.IO.Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.png");
        if (File.Exists(path))
            return new Image { Source = new BitmapImage(new Uri(path)), Width = size, Height = size, VerticalAlignment = VerticalAlignment.Center };
        return new Ellipse { Width = size, Height = size, Fill = new SolidColorBrush(Ember), VerticalAlignment = VerticalAlignment.Center };
    }
}
