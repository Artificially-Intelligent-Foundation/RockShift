using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Shapes;
using OpenSkydive.Design.Controls;
using OpenSkydive.Win.Shell;
using Windows.UI;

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
        if (model.IsListening)
        {
            levelMeter.UpdateLevels(model.Levels);
            voiceGlow.UpdateLevel(model.Levels[^1]);
        }

        micGlyph.Visibility = model.IsBusy ? Visibility.Collapsed : Visibility.Visible;
        stopGlyph.Visibility = model.IsBusy ? Visibility.Visible : Visibility.Collapsed;

        if (!model.IsListening)
        {
            if (inputBox.Text != model.Text) { updatingText = true; inputBox.Text = model.Text; updatingText = false; }
            var caption = model.Mode switch
            {
                HudMode.Steer => Loc.T("Bar_CaptionSteer"),
                HudMode.ContinueLast => Loc.T("Bar_CaptionContinue"),
                _ => model.StartFresh ? Loc.T(model.Phase == HudPhase.Running ? "Bar_CaptionNewReplaces" : "Bar_CaptionNew") : null,
            };
            captionBlock.Text = caption ?? "";
            captionBlock.Visibility = caption is null ? Visibility.Collapsed : Visibility.Visible;
            inputBox.PlaceholderText = model.Mode switch
            {
                HudMode.Steer => Loc.T("Bar_PlaceholderSteer"),
                HudMode.ContinueLast => Loc.T("Bar_PlaceholderContinue"),
                _ => Loc.T("Bar_Placeholder"),
            };
        }
        else
        {
            var hasTake = !string.IsNullOrEmpty(model.Text);
            listenText.Text = hasTake ? model.Text : model.ListeningStatus;
            listenText.HorizontalAlignment = hasTake ? HorizontalAlignment.Center : HorizontalAlignment.Right;
            listenText.FontSize = hasTake ? 16 : 15;
            listenText.Foreground = new SolidColorBrush(hasTake ? Colors.White : Color.FromArgb(190, 255, 255, 255));
        }

        var isIdle = model.Phase == HudPhase.Idle;
        statusIdleRow.Visibility = isIdle ? Visibility.Visible : Visibility.Collapsed;
        outputCard.Visibility = isIdle ? Visibility.Collapsed : Visibility.Visible;
        if (!isIdle && agentMenuOpen) agentMenuOpen = false;
        agentMenuCard.Visibility = isIdle && agentMenuOpen ? Visibility.Visible : Visibility.Collapsed;
        if (isIdle && agentMenuOpen) agentMenuCard.Update(model.Health?.Decider);
        if (isIdle) RefreshIdleCapsules();
        else outputCard.Update(model);
        RefreshTasks();
    }

    public void SetAgentMenuOpen(bool open)
    {
        if (agentMenuOpen == open) return;
        agentMenuOpen = open;
        model.Expanded = open;
        Refresh();
        onLayoutChanged();
    }

    void RefreshIdleCapsules()
    {
        idleCapsules.Children.Clear();
        if (model.Health?.Models is { } m)
        {
            idleCapsules.Children.Add(MakePill(CreateMcpGlyph(), $"MCP · {m.McpLabel}"));
            var agentBtn = ControlPalette.CreateBareButton();
            agentBtn.Content = MakeAgentPill(m.AgentGlyph, Loc.Format("Bar_AgentPill", m.AgentLabel), agentMenuOpen);
            agentBtn.Click += (_, _) => SetAgentMenuOpen(!agentMenuOpen);
            idleCapsules.Children.Add(agentBtn);
        }
        else
        {
            var text = model.Health is { Ok: true } h
                ? Loc.Format("Bar_Ready", h.Model ?? Loc.T("Bar_Model"), h.Provider ?? "provider")
                : Loc.T("Bar_Offline");
            idleCapsules.Children.Add(MakePill(model.Health is { Ok: true } ? "\uE950" : "\uE7BA", text));
        }
    }

    static Grid MakeAgentPill(string glyph, string text, bool open)
    {
        var host = new Grid
        {
            Height = 40,
            MaxWidth = 240,
            CornerRadius = new CornerRadius(20),
            Background = new SolidColorBrush(Color.FromArgb(255, 0x27, 0x27, 0x27)),
        };
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Padding = new Thickness(16, 0, 14, 0), VerticalAlignment = VerticalAlignment.Center };
        row.Children.Add(new FontIcon { Glyph = glyph, FontSize = 16, Foreground = new SolidColorBrush(Colors.White) });
        row.Children.Add(new TextBlock
        {
            Text = text,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Colors.White),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1,
            MaxWidth = 152,
        });
        row.Children.Add(new FontIcon
        {
            Glyph = open ? "\uE70E" : "\uE70D",
            FontSize = 12,
            Foreground = new SolidColorBrush(Colors.White),
            VerticalAlignment = VerticalAlignment.Center,
        });
        host.Children.Add(row);
        return host;
    }

    void RefreshTasks()
    {
        taskRows.Children.Clear();
        var items = board.Items;
        taskRows.Visibility = items.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        var now = DateTime.UtcNow;
        var show = Math.Min(items.Count, TaskBoard.MaxRows);
        for (var i = 0; i < show; i++)
            taskRows.Children.Add(MakeTaskRow(items[i], now));
        if (items.Count > TaskBoard.MaxRows)
            taskRows.Children.Add(MakePill("\uE712", Loc.Format("Bar_MoreRunning", items.Count - TaskBoard.MaxRows), maxWidth: 560));
    }

    static Grid MakeTaskRow(TaskBoard.Item item, DateTime now)
    {
        var active = item.IsActive(now);
        var secs = Math.Max(1, (int)(now - item.Updated).TotalSeconds);
        var elapsed = active ? (secs >= 60 ? $"{secs / 60}m {secs % 60}s" : $"{secs}s") : Loc.T("Bar_Done");

        var host = new Grid
        {
            Width = 560,
            Height = 40,
            CornerRadius = new CornerRadius(20),
            Background = new SolidColorBrush(Color.FromArgb(255, 0x27, 0x27, 0x27)),
            Padding = new Thickness(16, 0, 16, 0),
            ColumnSpacing = 8,
        };
        host.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        host.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        host.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        host.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        var icon = active ? OutputCard.CreateSparkleGlyph() : OutputCard.CreateCheckCircleGlyph();
        var agent = new TextBlock
        {
            Text = item.Agent,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Colors.White),
            VerticalAlignment = VerticalAlignment.Center,
        };
        var line = new TextBlock
        {
            Text = item.Line,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Color.FromArgb(220, 255, 255, 255)),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1,
            VerticalAlignment = VerticalAlignment.Center,
        };
        var time = new TextBlock
        {
            Text = elapsed,
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 14,
            FontWeight = Microsoft.UI.Text.FontWeights.Medium,
            Foreground = new SolidColorBrush(Color.FromArgb(170, 255, 255, 255)),
            VerticalAlignment = VerticalAlignment.Center,
        };
        Grid.SetColumn(icon, 0);
        Grid.SetColumn(agent, 1);
        Grid.SetColumn(line, 2);
        Grid.SetColumn(time, 3);
        host.Children.Add(icon);
        host.Children.Add(agent);
        host.Children.Add(line);
        host.Children.Add(time);
        return host;
    }

    static Grid MakePill(string glyph, string text, double maxWidth = 280) =>
        MakePill(new FontIcon { Glyph = glyph, FontSize = 16, Foreground = new SolidColorBrush(Colors.White) }, text, maxWidth);

    static Grid MakePill(UIElement icon, string text, double maxWidth = 280)
    {
        var host = new Grid
        {
            Height = 40,
            MaxWidth = maxWidth,
            CornerRadius = new CornerRadius(20),
            Background = new SolidColorBrush(Color.FromArgb(255, 0x27, 0x27, 0x27)),
        };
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
