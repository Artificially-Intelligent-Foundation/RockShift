using Microsoft.UI;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using Microsoft.UI.Xaml.Media.Imaging;
using Windows.UI;

namespace OpenSkydive.Win.Shell;

/// <summary>
/// Displays release updates from app/WhatsNew/whats-new.json matching macOS WhatsNewView
/// (680x760, centered 64px app icon + 24pt bold header, solid capsule tags, 16px corner radius cards).
/// </summary>
public sealed class WhatsNewWindow : Window
{
    public WhatsNewWindow(WhatsNewFeed feed)
    {
        WindowChrome.Configure(this, Loc.T("WhatsNew_Title"), 680, 760);

        var root = new Grid
        {
            RequestedTheme = ElementTheme.Dark,
            Background = new SolidColorBrush(WindowChrome.BgWindow)
        };

        var stack = new StackPanel { Spacing = 24, Padding = new Thickness(32, 32, 32, 32) };

        // Centered header matching WhatsNewView.swift:37-45
        var header = new StackPanel { Spacing = 8, HorizontalAlignment = HorizontalAlignment.Center };
        var iconPath = Path.Combine(AppContext.BaseDirectory, "Assets", "OpenSkydive.png");
        if (File.Exists(iconPath))
            header.Children.Add(new Image { Source = new BitmapImage(new Uri(iconPath)), Width = 64, Height = 64, HorizontalAlignment = HorizontalAlignment.Center });
        header.Children.Add(new TextBlock
        {
            Text = Loc.T("WhatsNew_Title"),
            FontSize = 24,
            FontWeight = Microsoft.UI.Text.FontWeights.Bold,
            HorizontalAlignment = HorizontalAlignment.Center,
            Foreground = new SolidColorBrush(WindowChrome.TextPrimary)
        });
        header.Children.Add(new TextBlock
        {
            Text = Loc.T("WhatsNew_Subtitle"),
            FontSize = 13,
            HorizontalAlignment = HorizontalAlignment.Center,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary)
        });
        stack.Children.Add(header);

        foreach (var release in feed.Releases)
        {
            var relGroup = new StackPanel { Spacing = 8 };
            relGroup.Children.Add(new TextBlock
            {
                Text = $"{release.Date} • v{release.Version}",
                FontSize = 13,
                FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
                Margin = new Thickness(4, 0, 0, 0)
            });

            foreach (var item in release.Items)
            {
                var cardBody = new StackPanel { Spacing = 12 };
                var (tagText, tagColor) = item.Tag.ToLowerInvariant() switch
                {
                    "improved" => (Loc.T("WhatsNew_Improved"), WindowChrome.Hex(0x007AFF)),
                    "fixed" => (Loc.T("WhatsNew_Fixed"), WindowChrome.Hex(0x8E8E93)),
                    _ => (Loc.T("WhatsNew_New"), WindowChrome.Hex(0xFF9500))
                };
                var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
                row.Children.Add(new Border
                {
                    Background = new SolidColorBrush(tagColor),
                    CornerRadius = new CornerRadius(999),
                    Padding = new Thickness(8, 3, 8, 3),
                    VerticalAlignment = VerticalAlignment.Center,
                    Child = new TextBlock
                    {
                        Text = tagText,
                        FontSize = 11,
                        FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                        Foreground = new SolidColorBrush(Colors.White)
                    }
                });
                row.Children.Add(new TextBlock
                {
                    Text = item.Pick(item.Heading),
                    FontSize = 17,
                    FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                    Foreground = new SolidColorBrush(WindowChrome.TextPrimary),
                    TextWrapping = TextWrapping.Wrap,
                    VerticalAlignment = VerticalAlignment.Center
                });
                cardBody.Children.Add(row);

                cardBody.Children.Add(new TextBlock
                {
                    Text = item.Pick(item.Lead),
                    FontSize = 14,
                    FontWeight = Microsoft.UI.Text.FontWeights.Medium,
                    Foreground = new SolidColorBrush(WindowChrome.TextPrimary),
                    TextWrapping = TextWrapping.Wrap
                });

                var body = item.Pick(item.Body);
                if (!string.IsNullOrWhiteSpace(body))
                    cardBody.Children.Add(new TextBlock
                    {
                        Text = body,
                        FontSize = 13,
                        Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
                        TextWrapping = TextWrapping.Wrap
                    });

                relGroup.Children.Add(new Border
                {
                    Background = new SolidColorBrush(Color.FromArgb(24, 255, 255, 255)),
                    CornerRadius = new CornerRadius(16),
                    Padding = new Thickness(16),
                    Child = cardBody
                });
            }
            stack.Children.Add(relGroup);
        }

        root.Children.Add(new ScrollViewer { Content = stack });
        Content = root;
    }
}
