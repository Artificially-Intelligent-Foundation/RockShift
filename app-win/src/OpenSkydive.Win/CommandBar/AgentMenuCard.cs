using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Design.Controls;
using Windows.UI;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Dark glass dropdown card for the Agent capsule (<c>docs/windows-parity/command-bar.md §3</c>):
/// picks decider mode, attached MCP agent, or built-in planner model via <c>POST /agent/decider</c>.
/// </summary>
public sealed partial class AgentMenuCard : Grid
{
    readonly StackPanel rows;
    readonly Action<Dictionary<string, object?>> onSelect;
    readonly Action onClose;

    public AgentMenuCard(Action<Dictionary<string, object?>> onSelect, Action onClose)
    {
        this.onSelect = onSelect;
        this.onClose = onClose;
        MinWidth = 250;
        CornerRadius = new CornerRadius(18);
        Background = new SolidColorBrush(Color.FromArgb(255, 0x27, 0x27, 0x27));
        Padding = new Thickness(6);
        HorizontalAlignment = HorizontalAlignment.Left;
        VerticalAlignment = VerticalAlignment.Top;
        Visibility = Visibility.Collapsed;

        rows = new StackPanel { Spacing = 0 };
        Children.Add(rows);
    }

    public void Update(DeciderStatus? decider)
    {
        rows.Children.Clear();
        var mode = decider?.Decider ?? "auto";
        var delegating = decider?.Delegating ?? false;
        var provider = decider?.Provider ?? "";

        rows.Children.Add(MakeHeader(Loc.T("Agent_DeciderMode")));
        rows.Children.Add(MakeRow(Loc.T("Agent_Auto"), mode == "auto", new() { ["decider"] = "auto" }));
        rows.Children.Add(MakeRow(Loc.T("Agent_McpOnly"), mode == "mcp", new() { ["decider"] = "mcp" }));
        rows.Children.Add(MakeRow(Loc.T("Agent_BuiltIn"), mode == "local", new() { ["decider"] = "local" }));

        if (decider?.Bridges is { Count: > 0 } bridges)
        {
            rows.Children.Add(MakeSeparator());
            rows.Children.Add(MakeHeader(Loc.T("Agent_Attached")));
            foreach (var b in bridges)
                rows.Children.Add(MakeRow(b.Label, delegating && b.Active, new() { ["decider"] = "auto", ["bridge_id"] = b.Id }));
        }

        if (decider?.Providers is { Count: > 0 } providers)
        {
            rows.Children.Add(MakeSeparator());
            rows.Children.Add(MakeHeader(Loc.T("Agent_BuiltInModel")));
            foreach (var p in providers)
                rows.Children.Add(MakeRow($"{p.Model} · {Loc.Word(p.Kind)} ({p.Name})", !delegating && provider == p.Name,
                    new() { ["decider"] = "local", ["provider"] = p.Name }));
        }
    }

    static TextBlock MakeHeader(string title) => new()
    {
        Text = title,
        FontFamily = new FontFamily("Segoe UI Variable Text"),
        FontSize = 12,
        FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
        Foreground = new SolidColorBrush(Color.FromArgb(165, 255, 255, 255)),
        Margin = new Thickness(10, 6, 10, 3),
    };

    static Border MakeSeparator() => new()
    {
        Height = 1,
        Background = new SolidColorBrush(Color.FromArgb(36, 255, 255, 255)),
        Margin = new Thickness(10, 5, 10, 5),
    };

    Button MakeRow(string title, bool isChecked, Dictionary<string, object?> body)
    {
        var hoverBg = new Border { CornerRadius = new CornerRadius(9), Background = new SolidColorBrush(Colors.Transparent) };
        var row = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 7,
            Padding = new Thickness(8, 5, 8, 5),
            VerticalAlignment = VerticalAlignment.Center,
        };
        row.Children.Add(new FontIcon
        {
            Glyph = "\uE73E",
            FontSize = 12,
            FontWeight = Microsoft.UI.Text.FontWeights.Bold,
            Foreground = new SolidColorBrush(Colors.White),
            Opacity = isChecked ? 1.0 : 0.0,
            Width = 14,
            VerticalAlignment = VerticalAlignment.Center,
        });
        row.Children.Add(new TextBlock
        {
            Text = title,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 13.5,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Colors.White),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1,
            VerticalAlignment = VerticalAlignment.Center,
        });

        var host = new Grid { HorizontalAlignment = HorizontalAlignment.Stretch };
        host.Children.Add(hoverBg);
        host.Children.Add(row);

        var btn = ControlPalette.CreateBareButton();
        btn.HorizontalAlignment = HorizontalAlignment.Stretch;
        btn.HorizontalContentAlignment = HorizontalAlignment.Stretch;
        btn.Content = host;
        btn.PointerEntered += (_, _) => hoverBg.Background = new SolidColorBrush(Color.FromArgb(41, 255, 255, 255));
        btn.PointerExited += (_, _) => hoverBg.Background = new SolidColorBrush(Colors.Transparent);
        btn.Click += (_, _) => { onClose(); onSelect(body); };
        return btn;
    }
}
