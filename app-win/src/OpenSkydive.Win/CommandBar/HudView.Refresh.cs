using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using OpenSkydive.Design.Controls;
using OpenSkydive.Design.Glass;

namespace OpenSkydive.CommandBar;

/// <summary>State-to-UI refresh helpers for <see cref="HudView"/>.</summary>
public sealed partial class HudView
{
    public void Refresh()
    {
        typingStack.Visibility = model.IsListening ? Visibility.Collapsed : Visibility.Visible;
        listeningRow.Visibility = model.IsListening ? Visibility.Visible : Visibility.Collapsed;
        levelMeter.Visibility = model.IsListening ? Visibility.Visible : Visibility.Collapsed;
        levelMeter.SetAnimating(model.IsListening);
        voiceGlow.Visibility = model.IsListening ? Visibility.Visible : Visibility.Collapsed;

        micGlyph.Visibility = model.IsBusy ? Visibility.Collapsed : Visibility.Visible;
        stopGlyph.Visibility = model.IsBusy ? Visibility.Visible : Visibility.Collapsed;

        if (!model.IsListening)
        {
            if (inputBox.Text != model.Text) { updatingText = true; inputBox.Text = model.Text; updatingText = false; }
            var caption = model.Mode switch
            {
                HudMode.Steer => "Steering the running task",
                HudMode.ContinueLast => "Continuing the last task · Ctrl+N for a new one",
                _ => model.StartFresh ? (model.Phase == HudPhase.Running ? "New task · replaces the running one" : "New task") : null,
            };
            captionBlock.Text = caption ?? "";
            captionBlock.Visibility = caption is null ? Visibility.Collapsed : Visibility.Visible;
            inputBox.PlaceholderText = model.Mode switch
            {
                HudMode.Steer => "Add a correction, or press Esc to stop",
                HudMode.ContinueLast => "Follow up on the last task",
                _ => "Describe a task for your PC",
            };
        }
        else
        {
            listenText.Text = string.IsNullOrEmpty(model.Text) ? model.ListeningStatus : model.Text;
        }

        var isIdle = model.Phase == HudPhase.Idle;
        statusIdleRow.Visibility = isIdle ? Visibility.Visible : Visibility.Collapsed;
        outputCard.Visibility = isIdle ? Visibility.Collapsed : Visibility.Visible;
        if (isIdle) RefreshIdleCapsules();
        else outputCard.Update(model);
        RefreshTasks();
    }

    void RefreshIdleCapsules()
    {
        idleCapsules.Children.Clear();
        if (model.Health?.Models is { } m)
        {
            idleCapsules.Children.Add(MakePill(CreateMcpGlyph(), $"MCP · {m.McpLabel}"));
            idleCapsules.Children.Add(MakePill(m.AgentGlyph, $"Agent · {m.AgentLabel}", maxWidth: 240));
        }
        else
        {
            var text = model.Health is { Ok: true } h ? $"{h.Model ?? "model"} · ready" : "Service offline · tasks will queue";
            idleCapsules.Children.Add(MakePill(model.Health is { Ok: true } ? "\uE950" : "\uE7BA", text));
        }
    }

    void RefreshTasks()
    {
        taskRows.Children.Clear();
        var items = board.Items;
        var show = Math.Min(items.Count, TaskBoard.MaxRows);
        for (var i = 0; i < show; i++)
            taskRows.Children.Add(MakePill("\uE950", $"{items[i].Agent} · {items[i].Line}", maxWidth: 560));
        if (items.Count > TaskBoard.MaxRows)
            taskRows.Children.Add(MakePill("\uE712", $"+{items.Count - TaskBoard.MaxRows} more", maxWidth: 140));
    }

    static Grid MakePill(string glyph, string text, double maxWidth = 280) =>
        MakePill(new FontIcon { Glyph = glyph, FontSize = 16, Foreground = new SolidColorBrush(Colors.White) }, text, maxWidth);

    static Grid MakePill(UIElement icon, string text, double maxWidth = 280)
    {
        var host = new Grid { Height = 40, MaxWidth = maxWidth };
        host.Children.Add(new GlassSurface { Family = GlassFamily.CommandBar, CornerRadius = new CornerRadius(20), IsHitTestVisible = false });
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Padding = new Thickness(16, 0, 16, 0), VerticalAlignment = VerticalAlignment.Center };
        row.Children.Add(icon);
        row.Children.Add(new TextBlock
        {
            Text = text,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Colors.White),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1,
        });
        host.Children.Add(row);
        return host;
    }

    static UIElement CreateWaveformGlyph()
    {
        var stack = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            Spacing = 2,
            HorizontalAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center,
            IsHitTestVisible = false,
        };
        var white = new SolidColorBrush(Colors.White);
        foreach (var h in new[] { 5.0, 10.0, 15.0, 10.0, 5.0 })
            stack.Children.Add(new Border { Width = 2, Height = h, CornerRadius = new CornerRadius(1), Background = white, VerticalAlignment = VerticalAlignment.Center });
        return stack;
    }

    static UIElement CreateMcpGlyph()
    {
        var canvas = new Canvas { Width = 16, Height = 16, VerticalAlignment = VerticalAlignment.Center, IsHitTestVisible = false };
        var white = new SolidColorBrush(Colors.White);
        static Line Edge(double x1, double y1, double x2, double y2, Brush stroke) => new()
        {
            X1 = x1, Y1 = y1, X2 = x2, Y2 = y2,
            Stroke = stroke, StrokeThickness = 1.1,
            StrokeDashArray = [1.4, 1.4],
        };
        canvas.Children.Add(Edge(3.5, 4, 12.5, 4, white));
        canvas.Children.Add(Edge(3.5, 4, 8, 12.5, white));
        canvas.Children.Add(Edge(12.5, 4, 8, 12.5, white));
        foreach (var (cx, cy) in new[] { (3.5, 4.0), (12.5, 4.0), (8.0, 12.5) })
        {
            var dot = new Ellipse { Width = 3.8, Height = 3.8, Fill = white };
            Canvas.SetLeft(dot, cx - 1.9);
            Canvas.SetTop(dot, cy - 1.9);
            canvas.Children.Add(dot);
        }
        return canvas;
    }
}
