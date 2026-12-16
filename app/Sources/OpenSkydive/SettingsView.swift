// Settings window: General (hotkeys, focus, voice language, mouse speed), Model, Agents and Service.
// The window is Liquid Glass (WindowGlass) and a glass capsule tab bar picks the page.
import SwiftUI

struct SettingsView: View {
    @ObservedObject var supervisor: ServiceSupervisor
    var onboarding: () -> Void
    @StateObject private var config = ConfigFile()
    @State private var tab = Self.initialTab
    @State private var agentReloads = 0

    static let tabs = [
        SettingsTab(id: "general", title: "General", symbol: "gearshape"),
        SettingsTab(id: "model", title: "Model", symbol: "cpu"),
        SettingsTab(id: "agents", title: "Agents", symbol: "person.2.wave.2"),
        SettingsTab(id: "service", title: "Service", symbol: "server.rack"),
    ]

    /// `--settings-tab general|model|agents|service` picks the first tab (for scripted screenshots).
    static var initialTab: String {
        guard let i = CommandLine.arguments.firstIndex(of: "--settings-tab"), i + 1 < CommandLine.arguments.count else { return "general" }
        return CommandLine.arguments[i + 1]
    }

    var body: some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Forms draw on the window's glass instead of their own opaque backdrop.
            .scrollContentBackground(.hidden)
            .background(WindowGlass())
            .frame(width: 640, height: 600)
            // One toolbar on every tab, so the window keeps its height: the tab bar in the middle and,
            // on Agents, a refresh button at the trailing edge.
            .toolbar {
                ToolbarItem(placement: .principal) { GlassTabBar(tabs: Self.tabs, selection: $tab) }
                ToolbarItem(placement: .primaryAction) {
                    Button { agentReloads += 1 } label: { Label("Reload", systemImage: "arrow.clockwise") }
                        .labelStyle(.iconOnly)
                        .help("Reload the connected agents")
                        .opacity(tab == "agents" ? 1 : 0)
                        .disabled(tab != "agents")
                }
            }
    }

    @ViewBuilder private var page: some View {
        switch tab {
        case "model": ModelSettings(config: config, supervisor: supervisor)
        case "agents": AgentsSettings(reloads: agentReloads)
        case "service": ServiceSettings(supervisor: supervisor)
        default: GeneralSettings(onboarding: onboarding)
        }
    }
}

struct GeneralSettings: View {
    @ObservedObject var settings = AppSettings.shared
    var onboarding: () -> Void

    var body: some View {
        Form {
            ShortcutSettingsSection(settings: settings)
            Section("App") {
                Toggle("Show OpenSkydive in the Dock", isOn: $settings.showInDock)
                Text("Off: OpenSkydive runs from the menu bar only and leaves the app switcher.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("While it works") {
                Toggle("Keep the command bar open and focused while it controls apps", isOn: $settings.keepFocusInHUD)
                LabeledContent("Mouse speed") {
                    Slider(value: $settings.mouseSpeed, in: 0.5...2).frame(width: 200).disabled(true)
                }
                Text("Reserved: today every click happens in the background and the pointer never moves.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VoiceSettingsSection(settings: settings)
            Section("Permissions") {
                ForEach(Permission.allCases) { p in
                    LabeledContent(p.title) {
                        Text(p.granted ? "Granted" : "Not granted").foregroundStyle(p.granted ? .green : .orange)
                    }
                }
                Button("Review permissions…", action: onboarding)
            }
        }
        .formStyle(.grouped)
    }
}

struct AgentsSettings: View {
    /// Bumped by the refresh button in the Settings toolbar.
    var reloads = 0
    @State private var agents: [AgentUsage] = []

    var body: some View {
        Form {
            Section {
                if agents.isEmpty {
                    Text("No agent has called the service yet.").foregroundStyle(.secondary)
                }
                ForEach(agents) { a in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.client).font(.system(size: 13, weight: .semibold))
                            Text("Last: \(a.lastCall) · \(ConnectedAgents.display(a.lastSeen))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(a.calls) \(a.unit)").monospacedDigit()
                        if a.failures > 0 { Text("· \(a.failures) failed").foregroundStyle(.orange).monospacedDigit() }
                    }
                }
            } header: {
                Text("Connected agents")
            } footer: {
                Text("From \(ConnectedAgents.logURL.path). Register an agent with its MCP config pointing at http://127.0.0.1:\(String(AppSettings.shared.servicePort))/mcp.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { agents = ConnectedAgents.load() }
        .onChange(of: reloads) { agents = ConnectedAgents.load() }
    }
}

struct ServiceSettings: View {
    @ObservedObject var supervisor: ServiceSupervisor

    var body: some View {
        Form {
            Section("Service") {
                LabeledContent("Status", value: supervisor.summary.replacingOccurrences(of: "Service: ", with: ""))
                LabeledContent("Endpoint", value: supervisor.baseURL.appendingPathComponent("mcp").absoluteString)
                LabeledContent("Version", value: supervisor.health?.version ?? "—")
                LabeledContent("Vision provider", value: supervisor.health?.provider ?? "—")
                LabeledContent("Model", value: supervisor.health?.model ?? "—")
                LabeledContent("Started", value: supervisor.health?.started.map(ConnectedAgents.display) ?? "—")
            }
            Section {
                HStack {
                    Button("Restart service") { supervisor.restartOwnedService() }.disabled(!supervisor.ownsService)
                    Button("Open service log") { NSWorkspace.shared.open(ConnectedAgents.logURL) }
                }
            } footer: {
                Text(supervisor.ownsService
                     ? "The app hosts this service and stops it when you quit."
                     : "Another process (for example a LaunchAgent) runs this service; restart it there to apply changes.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
