using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Media;
using Windows.Graphics.Capture;
using WinUI.Composition.Hlsl;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Refractive liquid glass for the command bar's windows, after macOS <c>glassEffect</c>: the WinUI.LiquidGlass
/// HLSL material (Snell refraction on a curved bezel, dispersion, blur) over a live copy of the desktop that
/// <see cref="DesktopFeed"/> puts under the glass. On by default; <c>OPENSKYDIVE_LIQUID_GLASS=0</c>, or a system
/// without borderless window capture or the Magnification API, keeps the blur-only <see cref="HudBackdrop"/>.
/// </summary>
static class LiquidGlass
{
    static bool? enabled;

    public static bool Enabled => enabled ??= Trace(Probe());
    public static event Action? Disabled;

    public static void Disable(string reason)
    {
        if (enabled == false) return;
        enabled = false;
        Trace($"disabled: {reason}");
        Disabled?.Invoke();
    }

    static bool Trace(bool on) { Trace($"enabled={on}"); return on; }

    static bool Probe()
    {
        if (Environment.GetEnvironmentVariable("OPENSKYDIVE_LIQUID_GLASS") == "0") return false;
        try
        {
            if (!GraphicsCaptureSession.IsSupported()) return false;
            if (!MagnifierSource.TryInitialize()) return false;
            // The material's native DLLs need the Visual C++ runtime (shipped beside the exe by build.ps1).
            foreach (var dll in new[] { "WinUI.Composition.Hlsl.dll", "WinUI.LiquidGlass.dll" })
                if (!System.Runtime.InteropServices.NativeLibrary.TryLoad(Path.Combine(AppContext.BaseDirectory, dll), out _)) return false;
            // Without IsBorderRequired (Windows 10 before 20348) a yellow capture border would frame the screen.
            if (!Windows.Foundation.Metadata.ApiInformation.IsPropertyPresent("Windows.Graphics.Capture.GraphicsCaptureSession", "IsBorderRequired"))
                return false;
            _ = GraphicsCaptureAccess.RequestAccessAsync(GraphicsCaptureAccessKind.Borderless).AsTask().ContinueWith(t =>
            {
                if (t.IsFaulted || t.Result != Windows.Security.Authorization.AppCapabilityAccess.AppCapabilityAccessStatus.Allowed)
                    Disable($"borderless={(t.IsFaulted ? t.Exception?.GetBaseException().Message : t.Result.ToString())}");
            });
            return true;
        }
        catch { return false; }
    }

    /// <summary>Diagnostics for parity runs: <c>OPENSKYDIVE_GLASS_TRACE=1</c> appends to liquid-glass.log in the log dir.</summary>
    public static void Trace(string line)
    {
        if (Environment.GetEnvironmentVariable("OPENSKYDIVE_GLASS_TRACE") != "1") return;
        var dir = Environment.GetEnvironmentVariable("OPENSKYDIVE_LOG_DIR") ?? Path.GetTempPath();
        try { File.AppendAllText(Path.Combine(dir, "liquid-glass.log"), $"{DateTime.Now:HH:mm:ss.fff} {line}{Environment.NewLine}"); } catch { }
    }

    /// <summary>
    /// The fill a <see cref="GlassBlob"/> draws over <see cref="Frost"/> during a morph: the same tint as
    /// <see cref="Dark"/>.
    /// </summary>
    public static readonly Windows.UI.Color BlobTint = Windows.UI.Color.FromArgb(115, 41, 41, 41);

    /// <summary>The command bar's dark glass (Glass.swift darkGlass, grey 0.16) as refractive material.</summary>
    public static Brush Dark(double radius) => new LiquidGlassBrush
    {
        CornerRadius = radius,
        BlurRadius = 18,
        Saturation = 1.5,
        // The bar's pills are 36-56 DIP tall: a narrow bezel keeps the bending at the rim, as macOS does, instead of
        // lensing the whole pill.
        RefractionStrength = 16,
        DispersionStrength = 0.6,
        BezelWidth = Math.Min(12, radius * 0.5),
        ShapeRoundness = 2,
        BorderThickness = 0,
        HighlightStrength = 0.35,
        InnerShadowStrength = 0,
        TintRed = 41 / 255.0, TintGreen = 41 / 255.0, TintBlue = 41 / 255.0,
        // macOS tints liquid glass far more lightly than a 0.78 alpha blend: over a light window its dark bar reads
        // mid-grey with the content bending at the edge (capture 2026-12-19). 0.45 keeps that look; an 18 DIP blur
        // keeps the output card readable over busy windows (founder 2026-12-19).
        TintOpacity = 0.45,
        FallbackColor = HudGlass.Tint,
    };

    /// <summary>Glass with no tint, rim or highlight: under a <see cref="GlassBlob"/> that draws them for a merged shape.</summary>
    public static Brush Frost(double radius) => new LiquidGlassBrush
    {
        CornerRadius = radius,
        BlurRadius = 18,
        Saturation = 1.5,
        RefractionStrength = 0,
        DispersionStrength = 0,
        BorderThickness = 0,
        HighlightStrength = 0,
        InnerShadowStrength = 0,
        TintOpacity = 0,
        FallbackColor = Windows.UI.Color.FromArgb(0, 0, 0, 0),
    };

    /// <summary>Keeps a brush's raster scale on its XAML root's, which the HLSL sampler cannot infer itself.</summary>
    public static void Bind(FrameworkElement element, Brush brush)
    {
        if (brush is not LiquidGlassBrush glass) return;
        void Sync() { if (element.XamlRoot is { } root) glass.RasterizationScale = root.RasterizationScale; }
        Sync();
        element.Loaded += (_, _) => Sync();
    }
}
