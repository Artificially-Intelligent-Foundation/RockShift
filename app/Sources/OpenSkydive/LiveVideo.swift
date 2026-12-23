// Live video configuration for supported streaming providers.
import SwiftUI

enum LiveVideo {
    /// A realtime service: the provider's "realtime" value, the provider the app adds, its models (first = default).
    struct Service {
        let kind: String
        let providerName: String
        let models: [String]
    }

    /// Gemini Live models take video over bidiGenerateContent (listed 2026-12-18; the first is the one measured);
    /// Doubao Seed-Realtime 1.0 is session model 1.3.0.0 (measured 2026-12-20).
    static let gemini = Service(kind: "gemini-live", providerName: "gemini-live",
                                models: ["gemini-3.1-flash-live-preview", "gemini-4-live", "gemini-3.8-live"])
    static let doubao = Service(kind: "doubao", providerName: "doubao-live", models: ["1.3.0.0"])
    static let services = [gemini, doubao]
    static let defaultModel = gemini.models[0]
    static let hostedProvider = "openskydive-cloud-live"

    static func service(_ kind: String) -> Service { services.first { $0.kind == kind } ?? gemini }
    static func kind(of p: ProviderEntry) -> String? { (p.raw["realtime"] as? String).flatMap { k in services.contains { $0.kind == k } ? k : nil } }

    /// The provider of the picked service: the one with the service's own name, else any of that service.
    @MainActor static func provider(in config: ConfigFile) -> Int? {
        let s = service(config.liveService)
        return config.providers.firstIndex { $0.name == s.providerName && kind(of: $0) == s.kind }
            ?? config.providers.firstIndex { kind(of: $0) == s.kind }
    }

    @MainActor static func name(in config: ConfigFile) -> String {
        provider(in: config).map { config.providers[$0].name } ?? service(config.liveService).providerName
    }

    /// Load the selected streaming provider.
    @MainActor static func load(into config: ConfigFile, agent: [String: Any]) {
        let realtime = agent["realtime"] as? Bool == true
        let planner = config.providers.firstIndex { $0.name == config.agentProvider && kind(of: $0) != nil }
        config.liveService = planner.flatMap { kind(of: config.providers[$0]) } ?? config.providers.compactMap(kind(of:)).first ?? gemini.kind
        config.liveOn = realtime && planner != nil
        config.liveWasOn = config.liveOn
        let models = service(config.liveService).models
        if let i = provider(in: config), !config.providers[i].model.isEmpty { config.liveModel = config.providers[i].model } else { config.liveModel = models[0] }
    }

    /// Picking a service keeps the model when that service has it, else takes the service's default.
    @MainActor static func pick(_ kind: String, in config: ConfigFile) {
        config.liveService = kind
        let models = service(kind).models
        if !models.contains(config.liveModel) { config.liveModel = models[0] }
    }

    /// Save the selected streaming provider.
    @MainActor static func apply(to config: ConfigFile) {
        if config.liveOn {
            let s = service(config.liveService)
            if let i = provider(in: config) {
                config.providers[i].model = config.liveModel
            } else {
                config.providers.append(ProviderEntry(raw: ["name": s.providerName, "realtime": s.kind, "model": config.liveModel,
                                                            "convention": "norm1000", "stream": true]))
            }
            config.agentProvider = name(in: config)
        } else if config.liveWasOn, config.providers.contains(where: { $0.name == config.agentProvider && kind(of: $0) != nil }) {
            config.agentProvider = ""
        } else if config.liveWasOn, config.agentProvider == hostedProvider {
            config.agentProvider = ""
        }
        config.liveWasOn = config.liveOn
    }

    /// A key the service can use: pasted (Keychain), or named by the provider's apiKeyEnv / apiKeyCommand.
    @MainActor static func hasKey(_ config: ConfigFile) -> Bool {
        if ModelKeys.has(name(in: config)) { return true }
        guard let i = provider(in: config) else { return false }
        let raw = config.providers[i].raw
        return !(raw["apiKeyEnv"] as? String ?? "").isEmpty || raw["apiKeyCommand"] != nil || raw["apiKey"] != nil
    }
}

/// The Live video section of Settings > Model.
struct LiveVideoSection: View {
    @ObservedObject var config: ConfigFile
    @Binding var pastedKey: String

    private var isDoubao: Bool { config.liveService == LiveVideo.doubao.kind }

    var body: some View {
        Section {
            Toggle("Turn on live video", isOn: Binding(
                get: { config.liveOn },
                set: { on in
                    config.liveOn = on
                    // Live video is the built-in planner: an "MCP agent only" decider would never run it.
                    if on && config.decider == "mcp" { config.decider = "local" }
                }
            ))
            Picker("Service", selection: Binding(get: { config.liveService }, set: { LiveVideo.pick($0, in: config); pastedKey = "" })) {
                Text(verbatim: "Gemini Live").tag(LiveVideo.gemini.kind)
                Text("Doubao Seed-Realtime (Volcengine)").tag(LiveVideo.doubao.kind)
            }
            if isDoubao {
                ModelKeyField(provider: LiveVideo.name(in: config), pasted: $pastedKey, label: "Doubao speech API key").id(LiveVideo.name(in: config))
            } else {
                ModelKeyField(provider: LiveVideo.name(in: config), pasted: $pastedKey, label: "Gemini API key").id(LiveVideo.name(in: config))
            }
            TextField("Live model", text: $config.liveModel)
            if config.liveOn && pastedKey.isEmpty && !LiveVideo.hasKey(config) {
                Group {
                    if isDoubao { Text("Paste a Doubao speech API key to use live video.") } else { Text("Paste a Gemini API key to use live video.") }
                }
                .font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Live video")
        } footer: {
            Group {
                if isDoubao {
                    Text("Sends video to Volcengine. Usage charges apply. Enable real-time audio and video calls in your Volcengine project.")
                } else {
                    Text("Sends video to Google. Usage charges apply.")
                }
            }
            .font(.caption).foregroundStyle(.secondary)
        }
    }
}
