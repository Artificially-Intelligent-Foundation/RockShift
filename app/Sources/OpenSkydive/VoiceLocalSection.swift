// Settings > Voice > Local models: the voice models that run on this computer (sherpa-onnx streaming
// models, served by the OpenSkydive service). Each row downloads, shows progress, cancels, uses or deletes
// a model; "Add model" takes a download link to a model archive, or a folder that already holds one.
// The first download also fetches the runtime (about 37 MB).
import AppKit
import SwiftUI

struct VoiceLocalSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var local: LocalVoiceModels
    @State private var adding = false
    @State private var name = ""
    @State private var link = ""
    @State private var checksum = ""

    var body: some View {
        Section {
            if let list = local.list, !list.runtime.supported {
                Text("Local voice models need an Apple silicon or Intel Mac, or a 64-bit Windows PC.").foregroundStyle(.secondary)
            }
            ForEach(local.list?.models ?? []) { m in row(m) }
            if adding { addForm } else {
                HStack {
                    Button("Add model…") { adding = true }
                    Button("Add folder…", action: chooseFolder)
                }
            }
            if let problem = local.problem {
                Text(problem).font(.caption).foregroundStyle(.red)
            }
        } header: {
            Text("Local models")
        } footer: {
            footer
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { local.refresh() }
    }

    /// The runtime size only once the service has said it (and only while the runtime is still to download).
    private var footer: Text {
        guard let r = local.list?.runtime, r.size > 0, !r.installed else {
            return Text("Local models recognise speech on this computer, with no account and no network once downloaded. Any sherpa-onnx streaming model works: a transducer, paraformer or CTC model with its tokens.txt.")
        }
        return Text("Local models recognise speech on this computer, with no account and no network once downloaded. Any sherpa-onnx streaming model works: a transducer, paraformer or CTC model with its tokens.txt. The first download adds the runtime (\(Self.megabytes(r.size))).")
    }

    @ViewBuilder private func row(_ m: LocalVoiceModel) -> some View {
        let engine = LocalVoiceModels.prefix + m.id
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(verbatim: m.displayName)
                    if settings.speechEngine == engine { Text("In use").font(.caption).foregroundStyle(.green) }
                }
                Text(verbatim: subtitle(m)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if m.downloading {
                    ProgressView(value: m.progress).frame(maxWidth: 260)
                } else if let e = m.error {
                    Text(verbatim: e).font(.caption).foregroundStyle(.red).lineLimit(3)
                }
            }
            Spacer()
            if m.downloading {
                Button("Cancel") { local.cancel(m.id) }
            } else if m.installed {
                if settings.speechEngine != engine { Button("Use") { settings.speechEngine = engine } }
                Button(m.builtin ? "Delete" : "Remove", role: .destructive) {
                    if settings.speechEngine == engine { settings.speechEngine = "apple" }
                    local.remove(m.id)
                }
            } else {
                Button("Download") { local.install(m.id) }
                if !m.builtin { Button("Remove", role: .destructive) { local.remove(m.id) } }
            }
        }
    }

    private func subtitle(_ m: LocalVoiceModel) -> String {
        var parts = [String]()
        if !m.detail.isEmpty { parts.append(m.displayDetail) }
        if !m.languages.isEmpty { parts.append(m.languages.map { AppLanguage.locale.localizedString(forLanguageCode: $0) ?? $0 }.joined(separator: ", ")) }
        if m.size > 0 { parts.append(Self.megabytes(m.size)) }
        return parts.joined(separator: " · ")
    }

    private var addForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Name", text: $name, prompt: Text(verbatim: "Paraformer zh-en"))
            TextField("Download link", text: $link, prompt: Text(verbatim: "https://…/model.tar.bz2"))
            TextField("SHA-256 (optional)", text: $checksum)
            HStack {
                Button("Cancel") { reset() }
                Button("Add and download") {
                    Task {
                        if await local.add(name: name, url: link.trimmingCharacters(in: .whitespaces), sha256: checksum.trimmingCharacters(in: .whitespaces)) != nil { reset() }
                    }
                }
                .disabled(!link.hasPrefix("http"))
            }
        }
    }

    private func reset() { adding = false; name = ""; link = ""; checksum = "" }

    /// A folder already on disk: the model is used where it is, never copied or deleted.
    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = String(ui: "Choose a folder with a sherpa-onnx streaming model (tokens.txt and .onnx files)")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { _ = await local.add(name: url.lastPathComponent, path: url.path) }
    }

    static func megabytes(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
