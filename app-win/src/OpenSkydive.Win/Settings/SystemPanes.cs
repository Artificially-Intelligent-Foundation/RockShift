using System.Diagnostics;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Design.Controls;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// Builds the Model, Connected Agents (with Antigravity decider), Service, and Permissions/Requirements panes
/// using macOS-style 37pt grouped rows and inset dividers.
/// </summary>
internal static class SystemPanes
{
    public static UIElement BuildModel(ConfigStore config, ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 4 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Model_ProviderSection")));

        var active = config.GetActive();
        var providerCombo = new ComboBox { Width = 220 };
        foreach (var p in config.Providers) providerCombo.Items.Add(p.Name);
        providerCombo.SelectedIndex = Math.Max(0, config.Providers.FindIndex(p => p.Name == config.ActiveProvider));

        var nameBox = new TextBox { Text = active?.Name ?? "", Width = 220 };
        var urlBox = new TextBox { Text = active?.BaseUrl ?? "", Width = 250 };
        var modelBox = new TextBox { Text = active?.Model ?? "", Width = 220 };
        var convCombo = new ComboBox { Width = 170 };
        foreach (var c in ConfigStore.Conventions) convCombo.Items.Add(c);
        convCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Conventions, active?.Convention ?? "norm1000"));
        var streamToggle = new TogglePillSwitch(active?.Stream ?? true, on => { if (active != null) active.Stream = on; });
        var apiKeyBox = new TextBox { Text = active?.ApiKeyEnv ?? "", PlaceholderText = Loc.T("Model_ApiKeyPlaceholder"), Width = 220 };

        void SyncProviderFields()
        {
            var cur = config.GetActive();
            if (cur == null) return;
            nameBox.Text = cur.Name;
            urlBox.Text = cur.BaseUrl;
            modelBox.Text = cur.Model;
            convCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Conventions, cur.Convention));
            streamToggle.IsOn = cur.Stream;
            apiKeyBox.Text = cur.ApiKeyEnv;
        }
        providerCombo.SelectionChanged += (_, _) =>
        {
            if (providerCombo.SelectedIndex < 0 || providerCombo.SelectedIndex >= config.Providers.Count) return;
            config.ActiveProvider = config.Providers[providerCombo.SelectedIndex].Name;
            SyncProviderFields();
        };

        var addBtn = new Button { Content = Loc.T("Model_AddProvider") };
        var removeBtn = new Button { Content = Loc.T("Model_RemoveProvider"), IsEnabled = config.Providers.Count > 1 };
        addBtn.Click += (_, _) =>
        {
            config.AddProvider();
            providerCombo.Items.Add(config.ActiveProvider);
            providerCombo.SelectedIndex = config.Providers.Count - 1;
            removeBtn.IsEnabled = config.Providers.Count > 1;
            SyncProviderFields();
        };
        removeBtn.Click += (_, _) =>
        {
            config.RemoveActive();
            providerCombo.Items.Clear();
            foreach (var p in config.Providers) providerCombo.Items.Add(p.Name);
            providerCombo.SelectedIndex = 0;
            removeBtn.IsEnabled = config.Providers.Count > 1;
            SyncProviderFields();
        };
        var providerBtns = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        providerBtns.Children.Add(addBtn);
        providerBtns.Children.Add(removeBtn);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Model_ActiveProvider"), providerCombo),
            WindowChrome.MakeLabeledRow(Loc.T("Model_Name"), nameBox),
            WindowChrome.MakeLabeledRow(Loc.T("Model_BaseUrl"), urlBox),
            WindowChrome.MakeLabeledRow(Loc.T("Model_ModelName"), modelBox),
            WindowChrome.MakeLabeledRow(Loc.T("Model_Coordinates"), convCombo),
            WindowChrome.MakeLabeledRow(Loc.T("Model_Stream"), streamToggle),
            WindowChrome.MakeLabeledRow(Loc.T("Model_ApiKeyEnv"), apiKeyBox),
            providerBtns
        ]));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Model_AgentSection")));
        var deciderCombo = new ComboBox { Width = 220 };
        foreach (var d in ConfigStore.Deciders) deciderCombo.Items.Add(d);
        deciderCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Deciders, config.Decider));

        var agyModelBox = new TextBox { Text = config.AntigravityModel, PlaceholderText = Loc.T("Model_AgyDefault"), Width = 220 };
        var speedCombo = new ComboBox { Width = 170 };
        foreach (var s in ConfigStore.Speeds) speedCombo.Items.Add(s);
        speedCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Speeds, config.Speed));

        var instrStack = new StackPanel { Spacing = 6 };
        instrStack.Children.Add(new TextBlock { Text = Loc.T("Model_Instructions"), FontSize = 13, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        var instrBox = new TextBox { Text = config.Instructions, AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, Height = 68 };
        instrStack.Children.Add(instrBox);

        var statusNote = WindowChrome.MakeGroupFooter(Loc.Format("Model_ConfigPath", config.ConfigPath));
        var btnRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var saveBtn = new Button { Content = Loc.T("Common_Save") };
        void CommitFields()
        {
            var cur = config.GetActive();
            if (cur != null)
            {
                cur.Name = nameBox.Text.Trim();
                cur.BaseUrl = urlBox.Text.Trim();
                cur.Model = modelBox.Text.Trim();
                cur.Convention = ConfigStore.Conventions[Math.Max(0, convCombo.SelectedIndex)];
                cur.Stream = streamToggle.IsOn;
                cur.ApiKeyEnv = apiKeyBox.Text.Trim();
                config.ActiveProvider = cur.Name;
            }
            config.Decider = ConfigStore.Deciders[Math.Max(0, deciderCombo.SelectedIndex)];
            config.AntigravityModel = agyModelBox.Text.Trim();
            config.Speed = ConfigStore.Speeds[Math.Max(0, speedCombo.SelectedIndex)];
            config.Instructions = instrBox.Text;
        }
        saveBtn.Click += (_, _) =>
        {
            CommitFields();
            statusNote.Text = config.Save() ? Loc.T("Common_Saved") : (config.Error ?? Loc.T("Common_Error"));
        };
        var restartBtn = new Button { Content = Loc.T("Model_SaveRestart"), IsEnabled = supervisor.OwnsService };
        restartBtn.Click += (_, _) =>
        {
            CommitFields();
            if (config.Save()) { supervisor.RestartOwnedService(); statusNote.Text = Loc.T("Common_Saved"); }
        };
        btnRow.Children.Add(saveBtn);
        btnRow.Children.Add(restartBtn);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(Loc.T("Model_Decider"), deciderCombo),
            WindowChrome.MakeLabeledRow(Loc.T("Model_AgyModel"), agyModelBox),
            WindowChrome.MakeLabeledRow(Loc.T("Model_Speed"), speedCombo),
            instrStack,
            btnRow
        ]));
        root.Children.Add(statusNote);
        return root;
    }

    public static UIElement BuildAgents(ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 4 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Agents_DeciderSection")));
        var agyBin = ConnectedAgentsStore.FindAntigravityBinary();
        var decider = supervisor.Health?.Decider;
        var attachedAgy = decider?.Attached == true && (decider.Client?.Contains("antigravity", StringComparison.OrdinalIgnoreCase) ?? false);
        var agyBadge = attachedAgy
            ? WindowChrome.MakePillBadge(Loc.T("Agents_Attached"), WindowChrome.StatusGreen)
            : agyBin != null
                ? WindowChrome.MakePillBadge(Loc.T("Agents_Installed"), WindowChrome.Hex(0x5AAEFF))
                : WindowChrome.MakePillBadge(Loc.T("Agents_NotInstalled"), WindowChrome.StatusAmber);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            WindowChrome.MakeLabeledRow(
                Loc.T("Agents_AntigravityTitle"), agyBadge,
                attachedAgy ? $"{decider?.Client}" : (agyBin ?? Loc.T("Agents_AntigravityHint")))
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Agents_AntigravityCmd")));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Agents_McpSection")));
        var listHost = new StackPanel { Spacing = 8 };
        void Reload()
        {
            listHost.Children.Clear();
            var agents = ConnectedAgentsStore.Load();
            if (agents.Count == 0)
            {
                listHost.Children.Add(WindowChrome.MakeCaption(Loc.T("Agents_Empty"), 12));
                return;
            }
            foreach (var a in agents)
            {
                var countText = a.Unit == "runs" ? Loc.Format("Agents_Runs", a.Calls) : Loc.Format("Agents_Calls", a.Calls);
                var badge = WindowChrome.MakePillBadge(countText, a.Failures > 0 ? WindowChrome.StatusAmber : WindowChrome.StatusGreen);
                listHost.Children.Add(WindowChrome.MakeLabeledRow(
                    a.Client, badge, $"{a.LastCall} · {ConnectedAgentsStore.DisplayTime(a.LastSeen)}"));
            }
        }
        Reload();
        var reloadBtn = new Button { Content = Loc.T("Common_Reload") };
        reloadBtn.Click += (_, _) => Reload();
        root.Children.Add(WindowChrome.MakeGroupedCard([listHost, reloadBtn]));
        root.Children.Add(WindowChrome.MakeGroupFooter(Loc.Format("Agents_EndpointHint", supervisor.Port)));
        return root;
    }

    public static UIElement BuildService(ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 4 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Pane_Service")));
        var h = supervisor.Health;

        var homeBox = new TextBox { Text = AppPrefs.Shared.ServiceHome, PlaceholderText = Loc.T("Service_HomePlaceholder"), Width = 240 };
        homeBox.TextChanged += (_, _) => { AppPrefs.Shared.ServiceHome = homeBox.Text.Trim(); AppPrefs.Shared.Save(); };

        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var restartBtn = new Button { Content = Loc.T("Service_Restart"), IsEnabled = supervisor.OwnsService };
        restartBtn.Click += (_, _) => supervisor.RestartOwnedService();
        var logBtn = new Button { Content = Loc.T("Service_OpenLog") };
        logBtn.Click += (_, _) =>
        {
            var dir = AppPrefs.StateDir;
            Directory.CreateDirectory(dir);
            Process.Start(new ProcessStartInfo("explorer.exe", dir) { UseShellExecute = true });
        };
        actions.Children.Add(restartBtn);
        actions.Children.Add(logBtn);

        root.Children.Add(WindowChrome.MakeGroupedCard([
            MakeValueRow(Loc.T("Service_StatusLabel"), supervisor.StatusText),
            MakeValueRow(Loc.T("Service_EndpointLabel"), $"http://127.0.0.1:{supervisor.Port}/mcp"),
            MakeValueRow(Loc.T("Service_VersionLabel"), h?.Version ?? "—"),
            MakeValueRow(Loc.T("Service_ProviderLabel"), h?.Provider ?? "—"),
            MakeValueRow(Loc.T("Service_ModelLabel"), h?.Model ?? "—"),
            MakeValueRow(Loc.T("Service_StartedLabel"), ConnectedAgentsStore.DisplayTime(h?.Started)),
            WindowChrome.MakeLabeledRow(Loc.T("Service_HomeLabel"), homeBox),
            actions
        ]));
        root.Children.Add(WindowChrome.MakeGroupFooter(
            supervisor.OwnsService ? Loc.T("Service_OwnedNote") : Loc.T("Service_ExternalNote")));
        return root;
    }

    public static UIElement BuildRequirements(Action openOnboarding)
    {
        var root = new StackPanel { Spacing = 4 };
        var host = new StackPanel { Spacing = 4 };
        root.Children.Add(host);

        async Task RefreshAsync()
        {
            host.Children.Clear();
            host.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Requirements_Checking")));
            var r = await RequirementsChecker.CheckAsync();
            host.Children.Clear();

            var recheckBtn = new Button { Content = Loc.T("Requirements_Recheck") };
            recheckBtn.Click += (_, _) => _ = RefreshAsync();
            var onbBtn = new Button { Content = Loc.T("Requirements_ReviewOnboarding") };
            onbBtn.Click += (_, _) => openOnboarding();
            var btnRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
            btnRow.Children.Add(recheckBtn);
            btnRow.Children.Add(onbBtn);

            host.Children.Add(WindowChrome.MakeGroupedCard([
                MakeCheckRow(Loc.T("Req_Helper"), r.HelperFound,
                    r.HelperFound ? (r.HelperAnswers ? $"{Loc.T("Req_HelperAnswering")} ({r.HelperVersion})" : r.HelperPath) : Loc.T("Req_HelperMissing")),
                MakeCheckRow(Loc.T("Req_Session"), r.InteractiveSession,
                    r.InteractiveSession ? Loc.Format("Req_SessionOk", r.SessionId) : Loc.T("Req_SessionFail")),
                MakeCheckRow(Loc.T("Req_Integrity"), r.NormalIntegrity,
                    r.NormalIntegrity ? Loc.T("Req_IntegrityOk") : Loc.Format("Req_IntegrityWarn", r.IntegrityLevel)),
                MakeCheckRow(Loc.T("Req_Antigravity"), r.AntigravityFound,
                    r.AntigravityFound ? r.AntigravityPath : Loc.T("Req_AntigravityMissing"))
            ]));
            host.Children.Add(WindowChrome.MakeGroupFooter(Loc.T("Requirements_NoTccNote")));
            host.Children.Add(WindowChrome.MakeGroupedCard([btnRow]));
        }

        _ = RefreshAsync();
        return root;
    }

    private static Grid MakeValueRow(string label, string value) =>
        WindowChrome.MakeLabeledRow(label, new TextBlock
        {
            Text = value,
            FontSize = 13,
            TextAlignment = TextAlignment.Right,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
            TextWrapping = TextWrapping.Wrap,
            MaxWidth = 280
        });

    private static Grid MakeCheckRow(string title, bool ok, string detail) =>
        WindowChrome.MakeLabeledRow(
            title,
            WindowChrome.MakePillBadge(ok ? Loc.T("Status_Ready") : Loc.T("Status_Check"), ok ? WindowChrome.StatusGreen : WindowChrome.StatusAmber),
            detail);
}
