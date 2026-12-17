// Settings > Voice > Voice models: every voice input model in one list, filtered All / Local / Remote
// with counts. Local: the recommended download, Apple's recognizer built into macOS, then more models
// (the rest of the catalog and the ones the user added by link or folder); Remote: Doubao on Volcengine.
// Each row: name with its state (Recommended, Installed, In use), one line on what it is good for, its
// languages and size; on the right a Download button (progress and Cancel while it runs) or Use, and a
// "…" menu to use or delete it. Local models are sherpa-onnx streaming models the service downloads
// and runs (src/voice); the first download also fetches the runtime.
import AppKit
import SwiftUI

struct VoiceLocalSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var local: LocalVoiceModels
    var doubaoReady: Bool
    @State private var filter = Filter.all
    @State private var adding = false
    @State private var name = ""
    @State private var link = ""
    @State private var checksum = ""

    enum Filter: Hashable { case all, local, remote }

    private var models: [LocalVoiceModel] { local.list?.models ?? [] }
    private var recommended: [LocalVoiceModel] { models.filter { $0.recommended == true } }
    private var more: [LocalVoiceModel] { models.filter { $0.recommended != true } }

    var body: some View {
        Section {
            Picker("Show", selection: $filter) {
                Text("All \(models.count + 2)").tag(Filter.all)
                Text("Local \(models.count + 1)").tag(Filter.local)
                Text("Remote \(1)").tag(Filter.remote)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            if let problem = local.problem { Text(problem).font(.caption).foregroundStyle(.red) }
        } header: {
            Text("Voice models")
        }
        if filter != .remote {
            if !recommended.isEmpty { Section("Recommended") { ForEach(recommended) { localRow($0) } } }
            Section("Built into macOS") {
                row(symbol: "apple.logo", name: Text("Apple dictation"), engine: "apple", badges: [Text("Installed")],
                    detail: Text("Streams as you talk with your vocabulary; one language per take."),
                    meta: String(ui: "On this Mac · no download"), showsMenu: false, trailing: { EmptyView() }, menu: { EmptyView() })
            }
            Section {
                ForEach(more) { localRow($0) }
                if adding { addForm } else {
                    HStack {
                        Button("Add model…") { adding = true }
                        Button("Add folder…", action: chooseFolder)
                    }
                }
            } header: {
                Text("More models")
            } footer: {
                footer.font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        if filter != .local {
            Section("Remote") {
                row(symbol: "cloud", name: Text("Doubao streaming ASR 2.0"), engine: "doubao",
                    badges: doubaoReady ? [Text("Ready")] : [],
                    detail: Text("Volcengine's cloud model: strong on Chinese, names and mixed speech. Audio is sent to Volcengine."),
                    meta: String(ui: "Needs an App ID and Access Token"), showsMenu: false, trailing: {
                        if !doubaoReady { Button("Set up") { settings.speechEngine = "doubao" } }
                    }, menu: { EmptyView() })
            }
        }
    }

    private func localRow(_ m: LocalVoiceModel) -> some View {
        let engine = LocalVoiceModels.prefix + m.id
        var badges = [Text]()
        if m.recommended == true { badges.append(Text("Recommended")) }
        if m.installed { badges.append(Text("Installed")) }
        return row(symbol: m.builtin ? "waveform" : "folder", name: Text(verbatim: m.displayName), engine: m.installed ? engine : nil,
                   badges: badges, detail: Text(verbatim: m.displayDetail), meta: meta(m), error: m.error,
                   showsMenu: m.installed || !m.builtin, trailing: {
            if m.downloading {
                ProgressView(value: m.progress).frame(width: 90)
                Button("Cancel") { local.cancel(m.id) }
            } else if !m.installed {
                Button { local.install(m.id) } label: { Label("Download", systemImage: "arrow.down.circle") }
            }
        }, menu: {
            if m.installed, settings.speechEngine != engine { Button("Use") { settings.speechEngine = engine } }
            Button(m.builtin ? "Delete" : "Remove", role: .destructive) {
                if settings.speechEngine == engine { settings.speechEngine = "apple" }
                local.remove(m.id)
            }
        })
    }

    /// One model: symbol, name with badges, a line on what it is good for, and its languages and size.
    /// `engine` nil: the model cannot be used yet. The trailing controls come before the "…" menu.
    private func row<Trailing: View, Actions: View>(symbol: String, name: Text, engine: String?, badges: [Text], detail: Text,
                                                    meta: String, error: String? = nil, showsMenu: Bool,
                                                    @ViewBuilder trailing: () -> Trailing, @ViewBuilder menu: () -> Actions) -> some View {
        let inUse = engine != nil && settings.speechEngine == engine
        return HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 15)).foregroundStyle(.secondary).frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    name.font(.system(size: 13, weight: .semibold))
                    ForEach(Array(badges.enumerated()), id: \.offset) { _, b in badge(b) }
                    if inUse { Label("In use", systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(.green) }
                }
                detail.font(.callout).foregroundStyle(.secondary).lineLimit(2)
                Text(verbatim: meta).font(.caption).foregroundStyle(.tertiary)
                if let error { Text(verbatim: error).font(.caption).foregroundStyle(.red).lineLimit(3) }
            }
            Spacer(minLength: 8)
            trailing()
            if let engine, !inUse { Button("Use") { settings.speechEngine = engine } }
            if showsMenu {
                Menu { menu() } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
        }
        .padding(.vertical, 2)
    }

    private func badge(_ t: Text) -> some View {
        t.font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.secondary.opacity(0.15)))
    }

    private func meta(_ m: LocalVoiceModel) -> String {
        var parts = m.languages.map { AppLanguage.locale.localizedString(forLanguageCode: $0) ?? $0 }
        if m.size > 0 { parts.append(m.installed ? Self.megabytes(m.size) : String(ui: "\(Self.megabytes(m.size)) download")) }
        if !m.builtin, parts.isEmpty { parts.append(String(ui: "Added by you")) }
        return parts.joined(separator: " · ")
    }

    /// The runtime size only once the service has said it (and only while the runtime is still to download).
    private var footer: Text {
        guard let r = local.list?.runtime, r.size > 0, !r.installed else {
            return Text("Local models recognise speech on this computer, with no account and no network once downloaded. Any sherpa-onnx streaming model works: a transducer, paraformer or CTC model with its tokens.txt.")
        }
        return Text("Local models recognise speech on this computer, with no account and no network once downloaded. Any sherpa-onnx streaming model works: a transducer, paraformer or CTC model with its tokens.txt. The first download adds the runtime (\(Self.megabytes(r.size))).")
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
