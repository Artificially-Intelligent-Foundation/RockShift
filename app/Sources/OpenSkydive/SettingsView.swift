// Settings window, laid out like System Settings: a sidebar with search and drawn pane icons
// (SettingsSidebar) beside the selected pane. The window is Liquid Glass (WindowGlass).
import SwiftUI

struct SettingsView: View {
    @ObservedObject var supervisor: ServiceSupervisor
    var onboarding: () -> Void
    @StateObject private var config = ConfigFile()
    @State private var pane = SettingsView.shownPane ?? (SettingsPane.initial.isAction ? .general : SettingsPane.initial)
    /// The open pane, kept for the rebuild a language change makes (LocalizedRoot), so the window stays on it.
    private static var shownPane: SettingsPane?
    private static let paneRequested = Notification.Name("OpenSkydiveSettingsPaneRequested")

    /// Shows `pane` in the Settings window: the open window switches to it, a new one starts on it.
    static func request(_ pane: SettingsPane) {
        shownPane = pane
        NotificationCenter.default.post(name: paneRequested, object: pane)
    }
    @State private var query = SettingsPane.initialQuery

    init(supervisor: ServiceSupervisor, onboarding: @escaping () -> Void) {
        self.supervisor = supervisor
        self.onboarding = onboarding
    }

    var body: some View {
        NavigationSplitView {
            SettingsSidebar(supervisor: supervisor, selection: $pane, query: query)
                .frame(minWidth: 230)
                .navigationSplitViewColumnWidth(min: 230, ideal: 230, max: 230)
                .toolbar(removing: .sidebarToggle)
        } detail: {
            page
                .id(pane)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $query, placement: .sidebar, prompt: "Search")
        .onChange(of: pane) { _, p in Self.shownPane = p }
        .onReceive(NotificationCenter.default.publisher(for: Self.paneRequested)) { n in
            if let p = n.object as? SettingsPane, SettingsPane.groups.flatMap({ $0 }).contains(p) { query = ""; pane = p }
        }
        .onChange(of: query, initial: true) {
            // The first match opens as you type, as in System Settings.
            if let first = SettingsPane.groups.flatMap({ $0 }).first(where: { !$0.isAction && $0.matches(query) }), !pane.matches(query) { pane = first }
        }
        .background(WindowGlass())
        .frame(width: 780, height: 620)
    }

    @ViewBuilder private var page: some View {
        switch pane {
        case .account: GeneralSettings()
        case .general: GeneralSettings()
        case .shortcuts: SettingsPage(pane: .shortcuts) { ShortcutSettingsSection(settings: AppSettings.shared) }
        case .voice: SettingsPage(pane: .voice) { VoiceSettingsSection(settings: AppSettings.shared) }
        case .skills: GeneralSettings()
        case .memory: MemorySettings(supervisor: supervisor)
        case .model: ModelSettings(config: config, supervisor: supervisor)
        case .agents: AgentsSettings()
        case .service: ServiceSettings(supervisor: supervisor)
        case .permissions: PermissionsSettings(onboarding: onboarding)
        case .support: GeneralSettings()
        }
    }
}

struct GeneralSettings: View {
    @ObservedObject var settings = AppSettings.shared
    @ObservedObject var updater = UpdateCheck.shared

    /// The slider moves whole seconds; the setting is an Int. No step: 58 tick marks would crowd the track.
    private var messageSeconds: Binding<Double> {
        Binding(get: { Double(settings.messageSeconds) },
                set: { settings.messageSeconds = OutputExpiry.clamp(Int($0.rounded())) })
    }

    var body: some View {
        SettingsPage(pane: .general) {
            Section("App") {
                Toggle("Show RockShift in the Dock", isOn: $settings.showInDock)
                Text("Off: RockShift runs from the menu bar only and leaves the app switcher.")
                    .font(.caption).foregroundStyle(.secondary)
                LanguagePicker()
            }
            Section("While it works") {
                LabeledContent("Command bar size") {
                    HStack {
                        Slider(value: $settings.hudScale, in: HUDScale.range, step: HUDScale.step).frame(width: 200)
                        Text(verbatim: "\(Int((settings.hudScale * 100).rounded()))%").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Text("Text and size change together. In the bar: ⌘- smaller, ⌘= larger, ⌘0 default; or say \"make the bar smaller\".")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Messages disappear after") {
                    HStack {
                        Slider(value: messageSeconds, in: Double(OutputExpiry.range.lowerBound)...Double(OutputExpiry.range.upperBound))
                            .frame(width: 200)
                        Text(verbatim: "\(settings.messageSeconds) s").monospacedDigit().frame(width: 44, alignment: .trailing)
                    }
                }
                Text("Results that need your attention stay visible.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Show results under the command bar", isOn: $settings.resultsAtBar)
                Text("Where you look: under the bar, or under its mark while it works. Off: next to where the task acted.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Mouse speed") {
                    Slider(value: $settings.mouseSpeed, in: 0.5...2).frame(width: 200).disabled(true)
                }
                Text("Reserved: today every click happens in the background and the pointer never moves.")
                    .font(.caption).foregroundStyle(.secondary)
            }

        }
    }

    @ViewBuilder private var updateRow: some View {
        switch updater.state {
        case .upToDate:
            LabeledContent("Version \(UpdateCheck.current)") {
                Button(updater.checking ? "Checking…" : "Check for Updates…") {
                    Task { await updater.check() }
                }
                .disabled(updater.checking)
            }
        case .available(let r):
            LabeledContent("RockShift v\(r.version) is available.") {
                Button("Download Update") { updater.startDownload(r) }
            }
        case .downloading(let r, let p):
            VStack(alignment: .leading, spacing: 6) {
                Text("Downloading v\(r.version) (\(Int((p * 100).rounded()))%)…")
                ProgressView(value: p)
            }
        case .verifying(let r):
            LabeledContent("Verifying RockShift v\(r.version)…") {
                ProgressView().controlSize(.small)
            }
        case .ready(let r, _):
            LabeledContent("RockShift v\(r.version) is ready to install.") {
                Button("Update & Restart") { updater.installAndRestart() }
                    .buttonStyle(.borderedProminent)
            }
        case .installing(let r):
            LabeledContent("Restarting into v\(r.version)…") {
                ProgressView().controlSize(.small)
            }
        case .failed(let r, let msg):
            LabeledContent(msg) {
                if let r {
                    Button("Retry") { updater.startDownload(r) }
                } else {
                    Button("Check for Updates…") { Task { await updater.check() } }
                }
            }
        }
    }
}
