using System.Numerics;
using Microsoft.Graphics.Canvas;
using Microsoft.Graphics.Canvas.Geometry;
using Microsoft.Graphics.Canvas.Text;
using Windows.UI;

namespace OpenSkydive.Companion;

/// <summary>
/// Renders the click-through agent cursor (rounded pointer + accent name pill + optional step caption)
/// offscreen with Win2D at the target monitor's exact DPI into premultiplied BGRA pixels.
/// </summary>
internal static class AgentCursorRenderer
{
    public const float DipWidth = 240f;
    public const float DipHeight = 76f;
    public const float TipDipX = 9f;
    public const float TipDipY = 9f;

    public static (byte[] Pixels, int WidthPx, int HeightPx) Render(string agent, string? caption, Color accent, bool dark, uint dpi)
    {
        var scale = Math.Max(1f, dpi / 96f);
        var wPx = (int)Math.Ceiling(DipWidth * scale);
        var hPx = (int)Math.Ceiling(DipHeight * scale);

        var device = CanvasDevice.GetSharedDevice();
        using var target = new CanvasRenderTarget(device, DipWidth, DipHeight, dpi);
        using (var ds = target.CreateDrawingSession())
        {
            ds.Clear(Color.FromArgb(0, 0, 0, 0));
            DrawPointer(ds, dark);
            DrawBadge(ds, agent, caption, accent);
        }
        return (target.GetPixelBytes(), wPx, hPx);
    }

    static void DrawPointer(CanvasDrawingSession ds, bool dark)
    {
        const float ox = 6f, oy = 6f, w = 22f, h = 23f;
        static Vector2 Pt(float x, float y) => new(ox + x * w, oy + y * h);

        using var pb = new CanvasPathBuilder(ds);
        pb.BeginFigure(Pt(0.24f, 0.08f));
        pb.AddLine(Pt(0.78f, 0.26f));
        pb.AddCubicBezier(Pt(0.95f, 0.32f), Pt(0.94f, 0.49f), Pt(0.76f, 0.54f));
        pb.AddQuadraticBezier(Pt(0.60f, 0.58f), Pt(0.55f, 0.72f));
        pb.AddCubicBezier(Pt(0.49f, 0.94f), Pt(0.30f, 0.95f), Pt(0.23f, 0.78f));
        pb.AddLine(Pt(0.06f, 0.25f));
        pb.AddCubicBezier(Pt(0.01f, 0.11f), Pt(0.11f, 0.03f), Pt(0.24f, 0.08f));
        pb.EndFigure(CanvasFigureLoop.Closed);
        using var geo = CanvasGeometry.CreatePath(pb);

        // Soft drop shadow
        using var shadowGeo = geo.Transform(Matrix3x2.CreateTranslation(0f, 1.5f));
        ds.FillGeometry(shadowGeo, Color.FromArgb(dark ? (byte)115 : (byte)80, 0, 0, 0));

        var fill = dark ? Color.FromArgb(255, 23, 23, 24) : Color.FromArgb(255, 255, 255, 255);
        var edge = dark ? Color.FromArgb(160, 255, 255, 255) : Color.FromArgb(56, 0, 0, 0);
        ds.FillGeometry(geo, fill);
        ds.DrawGeometry(geo, edge, 0.85f);
    }

    static void DrawBadge(CanvasDrawingSession ds, string agent, string? caption, Color accent)
    {
        if (string.IsNullOrWhiteSpace(agent)) return;
        const float bx = 24f, by = 24f, padX = 9f, padY = 4f, maxW = 196f;

        using var nameFmt = new CanvasTextFormat
        {
            FontFamily = "Segoe UI Variable Text",
            FontSize = 11.5f,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            WordWrapping = CanvasWordWrapping.NoWrap,
            TrimmingGranularity = CanvasTextTrimmingGranularity.Character,
        };
        using var nameLayout = new CanvasTextLayout(ds, agent, nameFmt, maxW - padX * 2, 20f);
        var hasCaption = !string.IsNullOrWhiteSpace(caption);
        CanvasTextLayout? capLayout = null;
        if (hasCaption)
        {
            using var capFmt = new CanvasTextFormat
            {
                FontFamily = "Segoe UI Variable Text",
                FontSize = 10.5f,
                FontWeight = Microsoft.UI.Text.FontWeights.Normal,
                WordWrapping = CanvasWordWrapping.NoWrap,
                TrimmingGranularity = CanvasTextTrimmingGranularity.Character,
            };
            capLayout = new CanvasTextLayout(ds, caption!, capFmt, maxW - padX * 2, 18f);
        }

        try
        {
            var contentW = (float)nameLayout.LayoutBounds.Width;
            var contentH = (float)nameLayout.LayoutBounds.Height;
            if (capLayout is not null)
            {
                contentW = Math.Max(contentW, (float)capLayout.LayoutBounds.Width);
                contentH += 2f + (float)capLayout.LayoutBounds.Height;
            }
            var pillW = Math.Min(maxW, Math.Max(42f, contentW + padX * 2));
            var pillH = contentH + padY * 2;
            var radius = hasCaption ? 11f : pillH / 2f;

            ds.FillRoundedRectangle(bx, by + 1.5f, pillW, pillH, radius, radius, Color.FromArgb(72, 0, 0, 0));
            ds.FillRoundedRectangle(bx, by, pillW, pillH, radius, radius, accent with { A = 235 });
            ds.DrawRoundedRectangle(bx, by, pillW, pillH, radius, radius, Color.FromArgb(76, 255, 255, 255), 0.75f);

            ds.DrawTextLayout(nameLayout, bx + padX, by + padY - 1f, Color.FromArgb(255, 255, 255, 255));
            if (capLayout is not null)
                ds.DrawTextLayout(capLayout, bx + padX, by + padY + (float)nameLayout.LayoutBounds.Height + 1f, Color.FromArgb(220, 255, 255, 255));
        }
        finally
        {
            capLayout?.Dispose();
        }
    }
}
