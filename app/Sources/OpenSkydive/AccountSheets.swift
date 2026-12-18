// The Account page's log-upload consent sheet (it lists every file before anything is sent). The plans sheet
// is in AccountPlansSheet.swift; the memory notes moved to Settings > Memory.
import SwiftUI

struct AccountLogsSheet: View {
    let client: AccountClient
    @Environment(\.dismiss) private var dismiss
    @State private var files: [AccountFile] = []
    @State private var note = ""
    @State private var result: String?
    @State private var sending = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Send logs to support").font(.title2.bold())
            Text("These files go to OpenSkydive support so they can find what went wrong. Keys and tokens are removed first; screenshots and screen contents are never sent.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            ForEach(files) { f in
                LabeledContent(f.name, value: ByteCountFormatter.string(fromByteCount: Int64(f.bytes), countStyle: .file))
            }
            TextField("What happened? (optional)", text: $note, axis: .vertical).lineLimit(3...6)
            if let result { Text(result).font(.callout).textSelection(.enabled) }
            HStack {
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(sending ? String(ui: "Sending…") : String(ui: "Send")) { send() }
                    .buttonStyle(.borderedProminent).disabled(sending || files.isEmpty || result != nil)
            }
        }
        .padding(24)
        .frame(width: 480)
        .task { files = (try? await client.logFiles()) ?? [] }
    }

    private func send() {
        sending = true
        Task {
            defer { sending = false }
            do { result = String(ui: "Sent. Quote ticket \(try await client.sendLogs(note: note)) when you contact support.") }
            catch { result = error.localizedDescription }
        }
    }
}

