using System.Text;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Documents;
using Microsoft.UI.Xaml.Media;
using Windows.UI;

namespace OpenSkydive.CommandBar;

/// <summary>Markdown for the output card: headings, paragraphs, lists, code fences, quotes and inline emphasis/code/links.</summary>
internal static class MarkdownView
{
    enum Kind { Para, Head, Item, Code, Quote, Rule }
    sealed class Block { public Kind Kind; public string Text = ""; public int Level; public string Marker = ""; }

    static readonly Brush TextBrush = new SolidColorBrush(Color.FromArgb(255, 0xE9, 0xE9, 0xE9));
    static readonly Brush MutedBrush = new SolidColorBrush(Color.FromArgb(170, 0xE9, 0xE9, 0xE9));

    public static FrameworkElement Build(string text, double fontSize = 12, bool semibold = false)
    {
        var root = new StackPanel { Spacing = Math.Max(3, fontSize * 0.35), HorizontalAlignment = HorizontalAlignment.Left };
        var blocks = Parse((text ?? "").Replace("\r\n", "\n"));
        if (blocks.Count == 0) { root.Children.Add(Paragraph(text ?? "", fontSize, semibold, TextBrush)); return root; }
        foreach (var b in blocks) root.Children.Add(Render(b, fontSize, semibold));
        return root;
    }

    static List<Block> Parse(string text)
    {
        var lines = text.Split('\n');
        var blocks = new List<Block>();
        var para = new List<string>();
        void Flush()
        {
            var s = string.Join("\n", para).Trim();
            if (s.Length > 0) blocks.Add(new Block { Kind = Kind.Para, Text = s });
            para.Clear();
        }
        var i = 0;
        while (i < lines.Length)
        {
            var line = lines[i];
            var trim = line.Trim();
            if (trim.StartsWith("```"))
            {
                Flush();
                var code = new List<string>();
                i++;
                while (i < lines.Length && !lines[i].Trim().StartsWith("```")) code.Add(lines[i++]);
                if (i < lines.Length) i++;
                blocks.Add(new Block { Kind = Kind.Code, Text = string.Join("\n", code) });
                continue;
            }
            if (trim.Length == 0) { Flush(); i++; continue; }
            var hashes = 0;
            while (hashes < trim.Length && hashes < 6 && trim[hashes] == '#') hashes++;
            if (hashes > 0 && hashes < trim.Length && trim[hashes] == ' ')
            {
                Flush();
                blocks.Add(new Block { Kind = Kind.Head, Level = hashes, Text = trim[(hashes + 1)..].Trim() });
                i++;
                continue;
            }
            var compact = trim.Replace(" ", "");
            if (compact is "---" or "***" or "___") { Flush(); blocks.Add(new Block { Kind = Kind.Rule }); i++; continue; }
            var indent = 0;
            while (indent < line.Length && (line[indent] == ' ' || line[indent] == '\t')) indent++;
            var item = ListItem(trim, Math.Min(4, indent / 2));
            if (item is not null) { Flush(); blocks.Add(item); i++; continue; }
            if (trim.StartsWith(">"))
            {
                Flush();
                var quote = new List<string>();
                while (i < lines.Length && lines[i].Trim().StartsWith(">"))
                {
                    var t = lines[i].Trim()[1..].Trim();
                    quote.Add(t);
                    i++;
                }
                blocks.Add(new Block { Kind = Kind.Quote, Text = string.Join(" ", quote) });
                continue;
            }
            para.Add(trim);
            i++;
        }
        Flush();
        return blocks;
    }

    static Block? ListItem(string trim, int depth)
    {
        foreach (var prefix in new[] { "- ", "* ", "+ " })
            if (trim.StartsWith(prefix)) return new Block { Kind = Kind.Item, Marker = "•", Text = trim[prefix.Length..], Level = depth };
        var digits = 0;
        while (digits < trim.Length && char.IsDigit(trim[digits])) digits++;
        if (digits > 0 && trim.AsSpan(digits).StartsWith(". "))
            return new Block { Kind = Kind.Item, Marker = trim[..digits] + ".", Text = trim[(digits + 2)..], Level = depth };
        return null;
    }

    static FrameworkElement Render(Block b, double size, bool semibold)
    {
        switch (b.Kind)
        {
            case Kind.Head:
                return Paragraph(b.Text, size + Math.Max(0, 4 - b.Level) * 2, true, TextBrush);
            case Kind.Code:
                return new Border
                {
                    CornerRadius = new CornerRadius(6),
                    Padding = new Thickness(8),
                    Background = new SolidColorBrush(Color.FromArgb(20, 255, 255, 255)),
                    Child = new TextBlock
                    {
                        Text = b.Text,
                        FontFamily = new FontFamily("Consolas"),
                        FontSize = Math.Max(10, size - 1),
                        Foreground = TextBrush,
                        TextWrapping = TextWrapping.Wrap,
                        IsTextSelectionEnabled = true,
                    },
                };
            case Kind.Quote:
                var q = new Grid { ColumnSpacing = 6 };
                q.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                q.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                var bar = new Border { Width = 2, CornerRadius = new CornerRadius(1), Background = new SolidColorBrush(Color.FromArgb(70, 255, 255, 255)), VerticalAlignment = VerticalAlignment.Stretch };
                var qt = Paragraph(b.Text, size, semibold, MutedBrush);
                Grid.SetColumn(bar, 0); Grid.SetColumn(qt, 1);
                q.Children.Add(bar); q.Children.Add(qt);
                return q;
            case Kind.Rule:
                return new Border { Height = 1, Background = new SolidColorBrush(Color.FromArgb(40, 255, 255, 255)), HorizontalAlignment = HorizontalAlignment.Stretch };
            case Kind.Item:
                var row = new Grid { ColumnSpacing = 6, Margin = new Thickness(b.Level * 14, 0, 0, 0) };
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
                row.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
                var mark = new TextBlock { Text = b.Marker, FontSize = size, Foreground = MutedBrush };
                var body = Paragraph(b.Text, size, semibold, TextBrush);
                Grid.SetColumn(mark, 0); Grid.SetColumn(body, 1);
                row.Children.Add(mark); row.Children.Add(body);
                return row;
            default:
                return Paragraph(b.Text, size, semibold, TextBrush);
        }
    }

    static TextBlock Paragraph(string text, double size, bool semibold, Brush brush)
    {
        var tb = new TextBlock
        {
            FontFamily = new FontFamily("Segoe UI Variable Text"), FontSize = size, Foreground = brush,
            TextWrapping = TextWrapping.Wrap, IsTextSelectionEnabled = true,
            FontWeight = semibold ? Microsoft.UI.Text.FontWeights.SemiBold : Microsoft.UI.Text.FontWeights.Normal,
        };
        AddInlines(tb, text, size, brush);
        return tb;
    }

    static void AddInlines(TextBlock tb, string s, double size, Brush brush)
    {
        var plain = new StringBuilder();
        void Flush()
        {
            if (plain.Length == 0) return;
            tb.Inlines.Add(new Run { Text = plain.ToString() });
            plain.Clear();
        }
        var i = 0;
        while (i < s.Length)
        {
            if (i + 1 < s.Length && ((s[i] == '*' && s[i + 1] == '*') || (s[i] == '_' && s[i + 1] == '_')))
            {
                var close = s.IndexOf(s[i].ToString() + s[i + 1], i + 2, StringComparison.Ordinal);
                if (close > i + 2)
                {
                    Flush();
                    var bold = new Bold();
                    bold.Inlines.Add(new Run { Text = s[(i + 2)..close] });
                    tb.Inlines.Add(bold);
                    i = close + 2;
                    continue;
                }
            }
            if (s[i] == '`')
            {
                var close = s.IndexOf('`', i + 1);
                if (close > i + 1)
                {
                    Flush();
                    tb.Inlines.Add(new Run { Text = s[(i + 1)..close], FontFamily = new FontFamily("Consolas"), FontSize = Math.Max(10, size - 1) });
                    i = close + 1;
                    continue;
                }
            }
            if (s[i] == '[')
            {
                var mid = s.IndexOf("](", i + 1, StringComparison.Ordinal);
                var end = mid > 0 ? s.IndexOf(')', mid + 2) : -1;
                if (mid > 0 && end > mid)
                {
                    var label = s[(i + 1)..mid];
                    var url = s[(mid + 2)..end].Trim();
                    if (Uri.TryCreate(url, UriKind.Absolute, out var uri))
                    {
                        Flush();
                        var link = new Hyperlink { NavigateUri = uri };
                        link.Inlines.Add(new Run { Text = label.Length > 0 ? label : url });
                        tb.Inlines.Add(link);
                        i = end + 1;
                        continue;
                    }
                }
            }
            if ((s[i] == '*' || s[i] == '_') && i + 1 < s.Length && !char.IsWhiteSpace(s[i + 1]))
            {
                var close = s.IndexOf(s[i], i + 1);
                if (close > i + 1 && !char.IsWhiteSpace(s[close - 1]))
                {
                    Flush();
                    var italic = new Italic();
                    italic.Inlines.Add(new Run { Text = s[(i + 1)..close] });
                    tb.Inlines.Add(italic);
                    i = close + 1;
                    continue;
                }
            }
            plain.Append(s[i++]);
        }
        Flush();
    }
}
