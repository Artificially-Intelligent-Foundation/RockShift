using System.Numerics;
using Microsoft.Graphics.Canvas.Text;
using Microsoft.Graphics.Canvas.UI.Xaml;
using Microsoft.UI;
using Microsoft.UI.Xaml;
using OpenSkydive.Win.Shell;
using Windows.UI;

namespace OpenSkydive.Win.Onboarding;

/// <summary>
/// Win2D animated 0/1 ASCII glow backdrop matching macOS OnboardingBackdrop.swift (app-shell.md §5):
/// #0B0B0D base, 22 DIP cells along the bottom 60%, flame->ember->peach->#FFF3E6 ramp,
/// glow centre per page (0.15, -0.7, 0.45).
/// </summary>
internal sealed class OnboardingBackdrop
{
    private static readonly Color BaseColor = WindowChrome.Hex(0x0B0B0D);
    private static readonly Color Flame = WindowChrome.Hex(0xFD3717);
    private static readonly Color Ember = WindowChrome.Hex(0xFD6C26);
    private static readonly Color Peach = WindowChrome.Hex(0xFDC799);
    private static readonly Color Core = WindowChrome.Hex(0xFFF3E6);
    private static readonly float[] PageCentres = [0.15f, -0.7f, 0.45f];

    private readonly CanvasControl _canvas;
    private readonly CanvasTextFormat _font = new()
    {
        FontFamily = "Consolas",
        FontSize = 15,
        FontWeight = Microsoft.UI.Text.FontWeights.Light
    };
    private float _targetCentre = 0.15f;
    private float _currentCentre = 0.15f;
    private double _elapsed;

    public FrameworkElement Element => _canvas;

    public OnboardingBackdrop()
    {
        _canvas = new CanvasControl
        {
            ClearColor = BaseColor,
            HorizontalAlignment = HorizontalAlignment.Stretch,
            VerticalAlignment = VerticalAlignment.Stretch,
            IsHitTestVisible = false
        };
        _canvas.Draw += OnDraw;
    }

    public void SetPage(int page)
    {
        _targetCentre = PageCentres[Math.Clamp(page, 0, PageCentres.Length - 1)];
        _canvas.Invalidate();
    }

    public void Step(double dt)
    {
        _elapsed += dt;
        _currentCentre += (_targetCentre - _currentCentre) * (float)Math.Min(1.0, dt * 3.5);
        _canvas.Invalidate();
    }

    private void OnDraw(CanvasControl sender, CanvasDrawEventArgs args)
    {
        var ds = args.DrawingSession;
        var w = (float)sender.ActualWidth;
        var h = (float)sender.ActualHeight;
        if (w <= 0 || h <= 0) return;

        var glowTop = h * 0.40f;
        var glowH = h * 0.60f;
        var cx = w * (0.5f + _currentCentre * 0.35f);
        var cy = h * 1.02f;
        var rx = w * 0.52f;
        var ry = glowH * 0.95f;

        const float cell = 22f;
        var cols = (int)(w / cell) + 1;
        var rows = (int)(glowH / cell) + 1;
        var t = (float)(_elapsed * 0.45);

        for (var r = 0; r < rows; r++)
        {
            var py = glowTop + r * cell;
            var dy = (py - cy) / ry;
            for (var c = 0; c < cols; c++)
            {
                var px = c * cell;
                var dx = (px - cx) / rx;
                var dist = MathF.Sqrt(dx * dx + dy * dy);
                var wave = 0.08f * MathF.Sin(c * 0.45f + t * 1.8f) * MathF.Cos(r * 0.5f - t * 1.3f);
                var intensity = Math.Clamp(1.05f - dist + wave, 0f, 1f);
                if (intensity <= 0.04f) continue;

                var color = SampleRamp(intensity);
                var alpha = (byte)(Math.Clamp(intensity * 0.85f, 0f, 0.9f) * 255);
                var glyph = ((c * 7 + r * 13 + (int)(_elapsed * 1.8)) & 1) == 0 ? "0" : "1";
                ds.DrawText(glyph, new Vector2(px + 4, py), Color.FromArgb(alpha, color.R, color.G, color.B), _font);
            }
        }
    }

    private static Color SampleRamp(float v)
    {
        if (v < 0.4f) return Lerp(Flame, Ember, v / 0.4f);
        if (v < 0.78f) return Lerp(Ember, Peach, (v - 0.4f) / 0.38f);
        return Lerp(Peach, Core, (v - 0.78f) / 0.22f);
    }

    private static Color Lerp(Color a, Color b, float t) => Color.FromArgb(
        255,
        (byte)(a.R + (b.R - a.R) * t),
        (byte)(a.G + (b.G - a.G) * t),
        (byte)(a.B + (b.B - a.B) * t));
}
