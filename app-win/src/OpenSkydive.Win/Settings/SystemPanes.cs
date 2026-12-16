using System.Diagnostics;
using Microsoft.UI.Xaml;
using Microsoft.UI.Xaml.Controls;
using Microsoft.UI.Xaml.Media;
using OpenSkydive.Win.Shell;

namespace OpenSkydive.Win.Settings;

/// <summary>
/// Builds the Model, Connected Agents (with Antigravity decider), Service, and Windows Requirements panes.
/// </summary>
internal static class SystemPanes
{
    public static UIElement BuildModel(ConfigStore config, ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 8 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Model_ProviderSection")));

        var pStack = new StackPanel { Spacing = 12 };
        var active = config.GetActive();
        var nameBox = new TextBox { Text = active?.Name ?? "", Width = 240 };
        var urlBox = new TextBox { Text = active?.BaseUrl ?? "", Width = 280 };
        var modelBox = new TextBox { Text = active?.Model ?? "", Width = 240 };
        var convCombo = new ComboBox { Width = 180 };
        foreach (var c in ConfigStore.Conventions) convCombo.Items.Add(c);
        convCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Conventions, active?.Convention ?? "norm1000"));
        var apiKeyBox = new TextBox { Text = active?.ApiKeyEnv ?? "", PlaceholderText = Loc.T("Model_ApiKeyPlaceholder"), Width = 240 };

        pStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_Name"), nameBox));
        pStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_BaseUrl"), urlBox));
        pStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_ModelName"), modelBox));
        pStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_Coordinates"), convCombo));
        pStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_ApiKeyEnv"), apiKeyBox));
        root.Children.Add(WindowChrome.MakeCard(pStack));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Model_AgentSection")));
        var aStack = new StackPanel { Spacing = 12 };
        var deciderCombo = new ComboBox { Width = 240 };
        foreach (var d in ConfigStore.Deciders) deciderCombo.Items.Add(d);
        deciderCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Deciders, config.Decider));

        var agyModelBox = new TextBox { Text = config.AntigravityModel, PlaceholderText = Loc.T("Model_AgyDefault"), Width = 240 };
        var speedCombo = new ComboBox { Width = 180 };
        foreach (var s in ConfigStore.Speeds) speedCombo.Items.Add(s);
        speedCombo.SelectedIndex = Math.Max(0, Array.IndexOf(ConfigStore.Speeds, config.Speed));

        var instrBox = new TextBox { Text = config.Instructions, AcceptsReturn = true, TextWrapping = TextWrapping.Wrap, Height = 72 };

        aStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_Decider"), deciderCombo));
        aStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_AgyModel"), agyModelBox));
        aStack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Model_Speed"), speedCombo));
        aStack.Children.Add(new TextBlock { Text = Loc.T("Model_Instructions"), FontSize = 14, Foreground = new SolidColorBrush(WindowChrome.TextPrimary) });
        aStack.Children.Add(instrBox);

        var statusNote = WindowChrome.MakeCaption(Loc.Format("Model_ConfigPath", config.ConfigPath));
        var btnRow = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8 };
        var saveBtn = new Button { Content = Loc.T("Common_Save") };
        void CommitFields()
        {
            if (active != null)
            {
                active.Name = nameBox.Text.Trim();
                active.BaseUrl = urlBox.Text.Trim();
                active.Model = modelBox.Text.Trim();
                active.Convention = ConfigStore.Conventions[Math.Max(0, convCombo.SelectedIndex)];
                active.ApiKeyEnv = apiKeyBox.Text.Trim();
                config.ActiveProvider = active.Name;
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
        aStack.Children.Add(btnRow);
        aStack.Children.Add(statusNote);
        root.Children.Add(WindowChrome.MakeCard(aStack));
        return root;
    }

    public static UIElement BuildAgents(ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 8 };

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Agents_DeciderSection")));
        var agyBin = ConnectedAgentsStore.FindAntigravityBinary();
        var decider = supervisor.Health?.Decider;
        var attachedAgy = decider?.Attached == true && (decider.Client?.Contains("antigravity", StringComparison.OrdinalIgnoreCase) ?? false);
        var agyBadge = attachedAgy
            ? WindowChrome.MakePillBadge(Loc.T("Agents_Attached"), WindowChrome.StatusGreen)
            : agyBin != null
                ? WindowChrome.MakePillBadge(Loc.T("Agents_Installed"), WindowChrome.Hex(0x5AAEFF))
                : WindowChrome.MakePillBadge(Loc.T("Agents_NotInstalled"), WindowChrome.StatusAmber);

        var agyStack = new StackPanel { Spacing = 8 };
        agyStack.Children.Add(WindowChrome.MakeLabeledRow(
            Loc.T("Agents_AntigravityTitle"), agyBadge,
            attachedAgy ? $"{decider?.Client}" : (agyBin ?? Loc.T("Agents_AntigravityHint"))));
        agyStack.Children.Add(WindowChrome.MakeCaption(Loc.T("Agents_AntigravityCmd")));
        root.Children.Add(WindowChrome.MakeCard(agyStack));

        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Agents_McpSection")));
        var listHost = new StackPanel { Spacing = 10 };
        void Reload()
        {
            listHost.Children.Clear();
            var agents = ConnectedAgentsStore.Load();
            if (agents.Count == 0)
            {
                listHost.Children.Add(WindowChrome.MakeCaption(Loc.T("Agents_Empty")));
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
        var reloadBtn = new Button { Content = Loc.T("Common_Reload"), Margin = new Thickness(0, 8, 0, 0) };
        reloadBtn.Click += (_, _) => Reload();
        var mcpCardStack = new StackPanel { Spacing = 8 };
        mcpCardStack.Children.Add(listHost);
        mcpCardStack.Children.Add(reloadBtn);
        mcpCardStack.Children.Add(WindowChrome.MakeCaption(Loc.Format("Agents_EndpointHint", supervisor.Port)));
        root.Children.Add(WindowChrome.MakeCard(mcpCardStack));
        return root;
    }

    public static UIElement BuildService(ServiceSupervisor supervisor)
    {
        var root = new StackPanel { Spacing = 8 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Pane_Service")));
        var h = supervisor.Health;
        var stack = new StackPanel { Spacing = 10 };
        stack.Children.Add(MakeValueRow(Loc.T("Service_StatusLabel"), supervisor.StatusText));
        stack.Children.Add(MakeValueRow(Loc.T("Service_EndpointLabel"), $"http://127.0.0.1:{supervisor.Port}/mcp"));
        stack.Children.Add(MakeValueRow(Loc.T("Service_VersionLabel"), h?.Version ?? "—"));
        stack.Children.Add(MakeValueRow(Loc.T("Service_ProviderLabel"), h?.Provider ?? "—"));
        stack.Children.Add(MakeValueRow(Loc.T("Service_ModelLabel"), h?.Model ?? "—"));
        stack.Children.Add(MakeValueRow(Loc.T("Service_StartedLabel"), ConnectedAgentsStore.DisplayTime(h?.Started)));

        var homeBox = new TextBox { Text = AppPrefs.Shared.ServiceHome, PlaceholderText = Loc.T("Service_HomePlaceholder"), Width = 280 };
        homeBox.TextChanged += (_, _) => { AppPrefs.Shared.ServiceHome = homeBox.Text.Trim(); AppPrefs.Shared.Save(); };
        stack.Children.Add(WindowChrome.MakeLabeledRow(Loc.T("Service_HomeLabel"), homeBox));

        var actions = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new Thickness(0, 6, 0, 0) };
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
        stack.Children.Add(actions);
        stack.Children.Add(WindowChrome.MakeCaption(
            supervisor.OwnsService ? Loc.T("Service_OwnedNote") : Loc.T("Service_ExternalNote")));

        root.Children.Add(WindowChrome.MakeCard(stack));
        return root;
    }

    public static UIElement BuildRequirements(Action openOnboarding)
    {
        var root = new StackPanel { Spacing = 8 };
        root.Children.Add(WindowChrome.MakeSectionLabel(Loc.T("Pane_Requirements")));
        var host = new StackPanel { Spacing = 12 };
        var card = WindowChrome.MakeCard(host);
        root.Children.Add(card);

        async Task RefreshAsync()
        {
            host.Children.Clear();
            host.Children.Add(WindowChrome.MakeCaption(Loc.T("Requirements_Checking")));
            var r = await RequirementsChecker.CheckAsync();
            host.Children.Clear();

            host.Children.Add(MakeCheckRow(
                Loc.T("Req_Helper"), r.HelperFound,
                r.HelperFound ? (r.HelperAnswers ? $"{Loc.T("Req_HelperAnswering")} ({r.HelperVersion})" : r.HelperPath) : Loc.T("Req_HelperMissing")));
            host.Children.Add(MakeCheckRow(
                Loc.T("Req_Session"), r.InteractiveSession,
                r.InteractiveSession ? Loc.Format("Req_SessionOk", r.SessionId) : Loc.T("Req_SessionFail")));
            host.Children.Add(MakeCheckRow(
                Loc.T("Req_Integrity"), r.NormalIntegrity,
                r.NormalIntegrity ? Loc.T("Req_IntegrityOk") : Loc.Format("Req_IntegrityWarn", r.IntegrityLevel)));
            host.Children.Add(MakeCheckRow(
                Loc.T("Req_Antigravity"), r.AntigravityFound,
                r.AntigravityFound ? r.AntigravityPath : Loc.T("Req_AntigravityMissing")));

            var row = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 8, Margin = new Thickness(0, 6, 0, 0) };
            var recheckBtn = new Button { Content = Loc.T("Requirements_Recheck") };
            recheckBtn.Click += (_, _) => _ = RefreshAsync();
            var onbBtn = new Button { Content = Loc.T("Requirements_ReviewOnboarding") };
            onbBtn.Click += (_, _) => openOnboarding();
            row.Children.Add(recheckBtn);
            row.Children.Add(onbBtn);
            host.Children.Add(row);
            host.Children.Add(WindowChrome.MakeCaption(Loc.T("Requirements_NoTccNote")));
        }

        _ = RefreshAsync();
        return root;
    }

    private static Grid MakeValueRow(string label, string value) =>
        WindowChrome.MakeLabeledRow(label, new TextBlock
        {
            Text = value,
            FontSize = 13,
            Foreground = new SolidColorBrush(WindowChrome.TextSecondary),
            TextWrapping = TextWrapping.Wrap,
            MaxWidth = 300
        });

    private static Grid MakeCheckRow(string title, bool ok, string detail) =>
        WindowChrome.MakeLabeledRow(
            title,
            WindowChrome.MakePillBadge(ok ? Loc.T("Status_Ready") : Loc.T("Status_Check"), ok ? WindowChrome.StatusGreen : WindowChrome.StatusAmber),
            detail);
}
