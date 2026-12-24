using System.Net.Http;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>Settings &gt; Memory: recent work with times and actions, and Reset memory.</summary>
internal static class MemoryPane
{
    sealed class MemoryRun
    {
        [JsonPropertyName("at")] public string? At { get; set; }
        [JsonPropertyName("instruction")] public string? Instruction { get; set; }
        [JsonPropertyName("actions")] public List<string>? Actions { get; set; }
    }

    sealed class MemoryList
    {
        [JsonPropertyName("runs")] public List<MemoryRun>? Runs { get; set; }
    }

    static readonly HttpClient Http = new(new SocketsHttpHandler { UseProxy = false }) { Timeout = TimeSpan.FromSeconds(5) };

    public static UIElement Build(ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 8 };
        var list = new StackPanel { Spacing = 8 };
        var status = WindowChrome.MakeCaption("", 12);
        root.Children.Add(list);

        async Task Load()
        {
            list.Children.Clear();
            try
            {
                var json = await Http.GetStringAsync(new Uri(supervisor.BaseUri, "/agent/memory"));
                var resp = JsonSerializer.Deserialize<MemoryList>(json);
                if (resp?.Runs is not { Count: > 0 })
                {
                    list.Children.Add(WindowChrome.MakeCaption(Loc.T("Memory_Empty"), 12));
                    return;
                }
                foreach (var r in resp.Runs)
                {
                    var card = new StackPanel { Spacing = 2 };
                    card.Children.Add(new TextBlock
                    {
                        Text = r.Instruction ?? "",
                        FontSize = 13,
                        FontWeight = Microsoft.UI.Text.FontWeights.SemiBold,
                        TextWrapping = TextWrapping.Wrap,
                        Foreground = new SolidColorBrush(WindowChrome.TextPrimary),
                    });
                    var meta = new List<string>();
                    if (!string.IsNullOrWhiteSpace(r.At)) meta.Add(FormatTime(r.At));
                    if (r.Actions is { Count: > 0 }) meta.Add(string.Join(" · ", r.Actions));
                    if (meta.Count > 0)
                        card.Children.Add(new TextBlock
                        {
                            Text = string.Join(" · ", meta),
                            FontSize = 11,
                            TextWrapping = TextWrapping.Wrap,
                            Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
                        });
                    list.Children.Add(card);
                }
            }
            catch
            {
                list.Children.Add(WindowChrome.MakeCaption(Loc.T("Memory_Empty"), 12));
            }
        }

        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var reload = new Button { Content = Loc.T("Common_Reload") };
        reload.Click += async (_, _) => await Load();
        var reset = new Button { Content = Loc.T("Memory_Reset") };
        reset.Click += async (_, _) =>
        {
            var dialog = new ContentDialog
            {
                XamlRoot = root.XamlRoot,
                Title = Loc.T("Memory_ResetTitle"),
                Content = Loc.T("Memory_ResetConfirm"),
                PrimaryButtonText = Loc.T("Memory_Reset"),
                CloseButtonText = Loc.T("Memory_Cancel"),
                DefaultButton = ContentDialogButton.Close,
            };
            if (await dialog.ShowAsync() != ContentDialogResult.Primary) return;
            try
            {
                using var content = new StringContent("{}", Encoding.UTF8, "application/json");
                using var resp = await Http.PostAsync(new Uri(supervisor.BaseUri, "/agent/memory/reset"), content);
                if (!resp.IsSuccessStatusCode) { status.Text = Loc.T("Memory_ResetFailed"); return; }
                status.Text = "";
                await Load();
            }
            catch
            {
                status.Text = Loc.T("Memory_ResetFailed");
            }
        };
        buttons.Children.Add(reload);
        buttons.Children.Add(reset);
        root.Children.Add(buttons);
        root.Children.Add(status);
        root.Loaded += async (_, _) => await Load();
        return root;
    }

    static string FormatTime(string raw) =>
        DateTimeOffset.TryParse(raw, out var d) ? d.LocalDateTime.ToString("g") : raw;
}
