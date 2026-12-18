using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;

namespace OpenSkydive.Design.Controls;

/// <summary>
/// A settings value field as macOS draws it in a grouped Form row: right-aligned text on the row itself, with no box,
/// no white fill and no accent underline in any state. WinUI's TextBox and PasswordBox templates paint a light
/// background and a 2 px accent line while focused; their lightweight-styling resources are replaced here, on the
/// control, before its template applies.
/// </summary>
public static class MacField
{
    static readonly string[] Backgrounds =
    [
        "TextControlBackground", "TextControlBackgroundPointerOver", "TextControlBackgroundFocused",
        "TextControlBackgroundDisabled", "TextControlBorderBrush", "TextControlBorderBrushPointerOver",
        "TextControlBorderBrushFocused", "TextControlBorderBrushDisabled",
    ];

    static readonly string[] Foregrounds =
    [
        "TextControlForeground", "TextControlForegroundPointerOver", "TextControlForegroundFocused",
    ];

    public static T Apply<T>(T field, Windows.UI.Color text) where T : Control
    {
        var clear = new SolidColorBrush(Colors.Transparent);
        foreach (var key in Backgrounds) field.Resources[key] = clear;
        var fg = new SolidColorBrush(text);
        foreach (var key in Foregrounds) field.Resources[key] = fg;
        var placeholder = new SolidColorBrush(Windows.UI.Color.FromArgb(110, 255, 255, 255));
        field.Resources["TextControlPlaceholderForeground"] = placeholder;
        field.Resources["TextControlPlaceholderForegroundPointerOver"] = placeholder;
        field.Resources["TextControlPlaceholderForegroundFocused"] = placeholder;
        // The PasswordBox reveal button and the TextBox clear button keep a light glyph on the dark row.
        field.Resources["TextControlButtonForeground"] = fg;
        field.Resources["TextControlButtonForegroundPointerOver"] = fg;
        field.Resources["TextControlBorderThemeThickness"] = new Thickness(0);
        field.Resources["TextControlBorderThemeThicknessFocused"] = new Thickness(0);
        field.BorderThickness = new Thickness(0);
        field.Background = clear;
        return field;
    }
}
