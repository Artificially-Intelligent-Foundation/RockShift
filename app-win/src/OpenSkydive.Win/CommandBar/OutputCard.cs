using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Design.Controls;
using OpenSkydive.Design.Glass;
using Windows.UI;

namespace OpenSkydive.CommandBar;

/// <summary>
/// Output card below the command bar: shows the running step or final result as a dark glass capsule,
/// expands downward to reveal the scrollable transcript, and shows a circular close disc once finished.
/// </summary>
public sealed partial class OutputCard : Grid
{
    readonly GlassSurface cardGlass;
    readonly FontIcon statusIcon;
    readonly TextBlock headerText;
    readonly FontIcon chevron;
    readonly ScrollViewer transcriptScroll;
    readonly StackPanel transcriptList;
    readonly Button closeDisc;
    readonly Action onToggleExpand;
    readonly Action onDismiss;

    public OutputCard(Action onToggleExpand, Action onDismiss)
    {
        this.onToggleExpand = onToggleExpand;
        this.onDismiss = onDismiss;
        MaxWidth = 560;
        ColumnSpacing = 8;
        ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        cardGlass = new GlassSurface
        {
            Family = GlassFamily.CommandBar,
            UseHostBackdrop = true,
            CornerRadius = new CornerRadius(20),
            IsHitTestVisible = false,
        };

        statusIcon = new FontIcon { FontSize = 16, Foreground = new SolidColorBrush(Colors.White), VerticalAlignment = VerticalAlignment.Center };
        headerText = new TextBlock
        {
            FontFamily = new FontFamily("Segoe UI Variable Text"),
            FontSize = 16,
            FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
            Foreground = new SolidColorBrush(Colors.White),
            TextTrimming = TextTrimming.CharacterEllipsis,
            MaxLines = 1,
            VerticalAlignment = VerticalAlignment.Center,
        };
        chevron = new FontIcon
        {
            Glyph = "\uE70D",
            FontSize = 12,
            Foreground = new SolidColorBrush(Color.FromArgb(170, 255, 255, 255)),
            VerticalAlignment = VerticalAlignment.Center,
        };

        var headerRow = new Grid { Height = 40, ColumnSpacing = 8, Padding = new Thickness(16, 0, 16, 0) };
        headerRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        headerRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        headerRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(statusIcon, 0);
        Grid.SetColumn(headerText, 1);
        Grid.SetColumn(chevron, 2);
        headerRow.Children.Add(statusIcon);
        headerRow.Children.Add(headerText);
        headerRow.Children.Add(chevron);

        var headerBtn = ControlPalette.CreateBareButton();
        headerBtn.Content = headerRow;
        headerBtn.Click += (_, _) => this.onToggleExpand();

        transcriptList = new StackPanel { Spacing = 4, Padding = new Thickness(16, 0, 16, 16) };
        transcriptScroll = new ScrollViewer
        {
            MaxHeight = 230,
            Visibility = Visibility.Collapsed,
            Content = transcriptList,
        };
        AutoHideScrollBar.Attach(transcriptScroll);

        var bodyStack = new StackPanel();
        bodyStack.Children.Add(headerBtn);
        bodyStack.Children.Add(transcriptScroll);

        var cardHost = new Grid();
        cardHost.Children.Add(cardGlass);
        cardHost.Children.Add(bodyStack);
        Grid.SetColumn(cardHost, 0);
        Children.Add(cardHost);

        var closeHost = new Grid { Width = 40, Height = 40 };
        closeHost.Children.Add(new GlassSurface
        {
            Family = GlassFamily.CommandBar,
            UseHostBackdrop = true,
            CornerRadius = new CornerRadius(20),
            IsHitTestVisible = false,
        });
        closeHost.Children.Add(new FontIcon { Glyph = "\uE711", FontSize = 13, Foreground = new SolidColorBrush(Colors.White) });
        closeDisc = ControlPalette.CreateBareButton();
        closeDisc.Width = 40;
        closeDisc.Height = 40;
        closeDisc.VerticalAlignment = VerticalAlignment.Top;
        closeDisc.Content = closeHost;
        closeDisc.Click += (_, _) => this.onDismiss();
        Grid.SetColumn(closeDisc, 1);
        Children.Add(closeDisc);
    }

    public void Update(HudModel model)
    {
        statusIcon.Glyph = model.Phase switch
        {
            HudPhase.Running => "\uE734",  // Sparkle / star
            HudPhase.Queued => "\uE823",   // Clock
            HudPhase.Failed => "\uE7BA",   // Warning
            HudPhase.Finished => "\uE73E", // Checkmark
            _ => "\uE950",
        };
        headerText.Text = model.Expanded ? "Output" : model.Activity;
        chevron.Glyph = model.Expanded ? "\uE70E" : "\uE70D";
        var closable = model.Phase is not (HudPhase.Running or HudPhase.Idle);
        closeDisc.Visibility = closable ? Visibility.Visible : Visibility.Collapsed;
        transcriptScroll.Visibility = model.Expanded ? Visibility.Visible : Visibility.Collapsed;

        if (model.Expanded)
        {
            transcriptList.Children.Clear();
            var lines = model.Transcript.Count > 0 ? model.Transcript : [model.Activity];
            foreach (var line in lines)
            {
                transcriptList.Children.Add(new TextBlock
                {
                    Text = line,
                    FontFamily = new FontFamily("Segoe UI Variable Text"),
                    FontSize = 12,
                    Foreground = new SolidColorBrush(Color.FromArgb(255, 0xE9, 0xE9, 0xE9)),
                    TextWrapping = TextWrapping.Wrap,
                    IsTextSelectionEnabled = true,
                });
            }
            transcriptScroll.ChangeView(null, transcriptScroll.ScrollableHeight, null, disableAnimation: true);
        }
    }
}
