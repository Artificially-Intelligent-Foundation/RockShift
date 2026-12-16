using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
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
            idleCapsules.Children.Add(MakePill("\uE968", $"MCP · {m.McpLabel}"));
            idleCapsules.Children.Add(MakePill(m.AgentGlyph, $"Agent · {m.AgentLabel}", maxWidth: 240));
        }
        else
        {
            var text = model.Health is { Ok: true } h ? $"{h.Model ?? "model"} · ready" : "Service offline · tasks will queue";
            idleCapsules.Children.Add(MakePill(model.Health is { Ok: true } ? "\uE950" : "\uE7BA", text));
        }
        if (!string.IsNullOrEmpty(ImeWarning))
        {
            var warn = MakePill("\uE7BA", "IME", maxWidth: 86);
            HoverTip.Attach(warn, ImeWarning);
            idleCapsules.Children.Add(warn);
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

    static Grid MakePill(string glyph, string text, double maxWidth = 280)
    {
        var host = new Grid { Height = 40, MaxWidth = maxWidth };
        host.Children.Add(new GlassSurface { Family = GlassFamily.CommandBar, UseHostBackdrop = true, CornerRadius = new CornerRadius(20), IsHitTestVisible = false });
        var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Padding = new Thickness(16, 0, 16, 0), VerticalAlignment = VerticalAlignment.Center };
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
        });
        host.Children.Add(row);
        return host;
    }
}
