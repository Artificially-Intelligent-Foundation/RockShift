import SwiftUI

struct ModelPreset: Identifiable {
    var id: String { entry.name }
    let entry: ProviderEntry
    let title: String
    let detail: String
    var badge: String? = nil
    var online = false
    var measured: String? = nil
    var brand: String? = nil

    static let qwen = ModelPreset(entry: .localDefault, title: String(ui: "Qwen4 on this Mac (oMLX)"),
                                  detail: String(ui: "**Runs on this Mac**: private, free and no quota. The model RockShift is measured with."),
                                  badge: String(ui: "Most accurate clicks"), measured: String(ui: "20/20 clicks"))
    static let ollama = ModelPreset(entry: ProviderEntry(raw: ["name": "ollama", "baseUrl": "http://127.0.0.1:11434/v1", "model": "qwen2.5vl:7b",
                                                                "convention": "pixels", "stream": true]),
                                    title: String(ui: "Qwen2.5-VL 7B on Ollama"),
                                    detail: String(ui: "**Easiest local install**: one app and one download. Smaller, and not yet measured with RockShift."))
    static let openrouter = ModelPreset(entry: ProviderEntry(raw: ["name": "openrouter", "baseUrl": "https://openrouter.ai/api/v1",
                                                                    "model": "qwen/qwen2.5-vl-72b-instruct", "apiKeyEnv": "OPENROUTER_API_KEY",
                                                                    "convention": "pixels", "stream": true]),
                                        title: "OpenRouter",
                                        detail: String(ui: "**Many models, one key**: Qwen2.5-VL 72B to start. Screenshots are sent to OpenRouter."), online: true)
}
