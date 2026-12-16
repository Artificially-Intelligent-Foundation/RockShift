using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Windows.Foundation;
using Windows.UI;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Bottom-edge reactive listening glow clipped inside the command bar capsule, driven by mic loudness.
/// </summary>
public sealed partial class VoiceGlow : Grid
{
    readonly Border glowBorder;

    public VoiceGlow()
    {
        IsHitTestVisible = false;
        VerticalAlignment = VerticalAlignment.Bottom;
        Height = 20;
        Opacity = 0.45;

        var grad = new LinearGradientBrush { StartPoint = new Point(0, 0.5), EndPoint = new Point(1, 0.5) };
        grad.GradientStops.Add(new GradientStop { Color = Color.FromArgb(0, 56, 189, 248), Offset = 0.05 });
        grad.GradientStops.Add(new GradientStop { Color = Color.FromArgb(180, 56, 189, 248), Offset = 0.25 });
        grad.GradientStops.Add(new GradientStop { Color = Color.FromArgb(200, 168, 85, 247), Offset = 0.50 });
        grad.GradientStops.Add(new GradientStop { Color = Color.FromArgb(180, 244, 114, 182), Offset = 0.75 });
        grad.GradientStops.Add(new GradientStop { Color = Color.FromArgb(0, 244, 114, 182), Offset = 0.95 });

        glowBorder = new Border
        {
            CornerRadius = new CornerRadius(28),
            Background = grad,
            BorderThickness = new Thickness(0, 0, 0, 2),
            BorderBrush = grad,
        };
        Children.Add(glowBorder);
    }

    public void UpdateLevel(double level)
    {
        var loud = level > 0.121 ? Math.Min(1.0, level * 15.5 / 12.0) : 0.0;
        Opacity = 0.35 + 0.60 * loud;
        Height = 14 + 12 * loud;
    }
}
