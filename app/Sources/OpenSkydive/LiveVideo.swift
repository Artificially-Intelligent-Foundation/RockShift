// Settings > Model > Live video: turns on the Gemini Live planner (src/agent/realtime.js) without editing
// config.json. On means agent.realtime true, a provider with "realtime": "gemini-live" and the picked Live
// model, and that provider as agent.provider, which the service prefers over a hosted model
// (src/agent/runs.js plannerName), so signed-in and signed-out users both run it on their own key. The key
// is pasted into the same Keychain field as any provider's (ModelKeys.swift), so it reaches the service as
// OPENSKYDIVE_KEY_GEMINI_LIVE when the app restarts it.
// Signed in with a plan that includes Mars-Live (account `live`), the picker offers it first, as "Mars-Live 1.0 ·
// Cloud": no key, no provider entry; on means agent.realtime true and agent.provider `hostedProvider`, which the
// service adds from the account (docs/account.md "Mars-Live").
import SwiftUI

enum LiveVideo {
    static let providerName = "gemini-live"
    static let defaultModel = "gemini-3.1-flash-live-preview"
    /// Live models that take video (bidiGenerateContent, listed 2026-12-18); the first is the one measured.
    static let models = [defaultModel, "gemini-4-live", "gemini-3.8-live"]
    /// The service's Mars-Live provider (src/account/index.js LIVE_PROVIDER) and the picker's tag for it.
    static let hostedProvider = "openskydive-cloud-live"
    static let hosted = "mars-live"
    static let hostedFallbackName = "Mars-Live 1.0"

    static func isLive(_ p: ProviderEntry) -> Bool { (p.raw["realtime"] as? String) == "gemini-live" }

    /// The Live provider in config.json: the one named gemini-live, else any Gemini Live provider.
    @MainActor static func provider(in config: ConfigFile) -> Int? {
        config.providers.firstIndex { $0.name == providerName && isLive($0) } ?? config.providers.firstIndex(where: isLive)
    }

    @MainActor static func name(in config: ConfigFile) -> String {
        provider(in: config).map { config.providers[$0].name } ?? providerName
    }

    @MainActor static func load(into config: ConfigFile, agent: [String: Any]) {
        let i = provider(in: config)
        let realtime = agent["realtime"] as? Bool == true
        if realtime && config.agentProvider == hostedProvider {
            config.liveOn = true
            config.liveModel = hosted
        } else {
            config.liveOn = realtime && i != nil && config.agentProvider == config.providers[i!].name
            if let i, !config.providers[i].model.isEmpty { config.liveModel = config.providers[i].model }
        }
        config.liveWasOn = config.liveOn
    }

    /// Before a save: on adds or updates the Live provider and makes it the planner; off hands the planner back.
    @MainActor static func apply(to config: ConfigFile) {
        if config.liveOn && config.liveModel == hosted {
            config.agentProvider = hostedProvider
        } else if config.liveOn {
            if let i = provider(in: config) {
                config.providers[i].model = config.liveModel
            } else {
                config.providers.append(ProviderEntry(raw: ["name": providerName, "realtime": "gemini-live", "model": config.liveModel,
                                                            "convention": "norm1000", "stream": true]))
            }
            config.agentProvider = name(in: config)
        } else if config.liveWasOn, let i = provider(in: config), config.agentProvider == config.providers[i].name {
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
    /// The account's Mars-Live model name; nil signed out or without a plan that includes it.
    var hostedModel: String?

    private var hostedPicked: Bool { config.liveModel == LiveVideo.hosted }

    var body: some View {
        Section {
            Toggle(isOn: Binding(
                get: { config.liveOn },
                set: { on in
                    config.liveOn = on
                    // Live is the built-in planner: an "MCP agent only" decider would never run it.
                    if on && config.decider == "mcp" { config.decider = "local" }
                }
            )) {
                if hostedPicked { Text("Live video") } else { Text("Live video (Gemini Live)") }
            }
            Picker("Live model", selection: $config.liveModel) {
                if hostedModel != nil || hostedPicked {
                    Text(verbatim: "\(hostedModel ?? LiveVideo.hostedFallbackName) · \(String(ui: "Cloud"))").tag(LiveVideo.hosted)
                }
                ForEach(LiveVideo.models, id: \.self) { Text(verbatim: $0).tag($0) }
            }
            if hostedPicked {
                if hostedModel == nil {
                    Text("Sign in with a plan that includes Mars-Live to use it.").font(.caption).foregroundStyle(.red)
                }
            } else {
                ModelKeyField(provider: LiveVideo.name(in: config), pasted: $pastedKey, label: "Gemini API key")
                if config.liveOn && pastedKey.isEmpty && !LiveVideo.hasKey(config) {
                    Text("Paste a Gemini API key to use live video.").font(.caption).foregroundStyle(.red)
                }
            }
        } header: {
            Text("Live video")
        } footer: {
            if hostedPicked {
                Text("The built-in agent plans with Mars-Live 1.0 and sees the window it works on as video, at most 1 frame per second. It uses your plan's credits; no API key is needed. Use Save and restart service to apply.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
            Text("The built-in agent plans with Gemini Live and sees the window it works on as video, at most 1 frame per second. Google bills every frame to your key, signed in or not. Use Save and restart service to apply.")
                .font(.caption).foregroundStyle(.secondary)
            }
        }
        .onAppear {
            // Signed in with Mars-Live and no own Live provider yet: the picker starts on Mars-Live.
            if hostedModel != nil, !config.liveOn, LiveVideo.provider(in: config) == nil { config.liveModel = LiveVideo.hosted }
        }
    }
}
