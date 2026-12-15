// Settings window: General (hotkeys, focus, voice language, mouse speed), Model, Agents and Service.
import SwiftUI

struct SettingsView: View {
    @ObservedObject var supervisor: ServiceSupervisor
    var onboarding: () -> Void
    @StateObject private var config = ConfigFile()
    @State private var tab = Self.initialTab

    /// `--settings-tab general|model|agents|service` picks the first tab (for scripted screenshots).
    static var initialTab: String {
        guard let i = CommandLine.arguments.firstIndex(of: "--settings-tab"), i + 1 < CommandLine.arguments.count else { return "general" }
        return CommandLine.arguments[i + 1]
    }

    var body: some View {
        TabView(selection: $tab) {
            GeneralSettings(onboarding: onboarding)
                .tabItem { Label("General", systemImage: "gearshape") }.tag("general")
            ModelSettings(config: config, supervisor: supervisor)
                .tabItem { Label("Model", systemImage: "cpu") }.tag("model")
            AgentsSettings()
                .tabItem { Label("Agents", systemImage: "person.2.wave.2") }.tag("agents")
            ServiceSettings(supervisor: supervisor)
                .tabItem { Label("Service", systemImage: "server.rack") }.tag("service")
        }
        .padding(.top, 28)
        .frame(width: 640, height: 600)
    }
}

struct GeneralSettings: View {
    @ObservedObject var settings = AppSettings.shared
    var onboarding: () -> Void

    var body: some View {
        Form {
            Section("Shortcuts") {
                LabeledContent("Open or close the command bar") { HotkeyRecorder(combo: $settings.launcherHotkey) }
                LabeledContent("Stop the current task") { HotkeyRecorder(combo: $settings.stopHotkey) }
                Text("Esc in the command bar also stops. ⌃Space is left alone: macOS uses it to switch input sources.")
                    .font(.caption).foregroundStyle(.secondary)
            }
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
            Section("Voice") {
                Toggle("Start listening when the command bar opens", isOn: $settings.listenOnOpen)
                Picker("Language", selection: $settings.speechLanguage) {
                    Text("Automatic (follow the input source)").tag(SpeechLanguage.automatic)
                    Divider()
                    ForEach(SpeechLanguage.choices, id: \.id) { Text($0.name).tag($0.id) }
                }
                Text("Speech is recognised in one language per take. Automatic uses the keyboard input source that is active when listening starts: Pinyin listens in Chinese, ABC in English. English words inside Chinese speech are usually kept.")
                    .font(.caption).foregroundStyle(.secondary)
            }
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
        .toolbar { Button("Reload") { agents = ConnectedAgents.load() } }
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
