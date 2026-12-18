// The sheet behind Connect on a Settings > Connected Agents card: 1. copy the prompt, 2. paste it into the
// agent (opening the app when it is installed), 3. a live check that reads the service log every two seconds
// and says Connected once the agent has called. The hand-made route and the verified guide sit below.
import AppKit
import SwiftUI

struct AgentConnectSheet: View {
    let spec: AgentSpec
    @Environment(\.dismiss) private var dismiss
    @State private var connected: AgentUsage?
    @State private var handOpen = false

    private var appURL: URL? { spec.bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                spec.tile
                VStack(alignment: .leading, spacing: 3) {
                    Text("Connect \(spec.name)").font(.title2.weight(.semibold))
                    Text(verbatim: spec.summary).foregroundStyle(.secondary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    SetupStep(n: 1, title: "Copy the setup prompt") {
                        SnippetBox(text: spec.prompt, maxHeight: 190)
                        HStack {
                            CopyButton(text: spec.prompt, title: "Copy prompt", prominent: true)
                            if let appURL {
                                Button { NSWorkspace.shared.openApplication(at: appURL, configuration: .init()) } label: {
                                    Label("Open \(spec.name)", systemImage: "arrow.up.forward.app")
                                }
                            }
                        }
                    }
                    SetupStep(n: 2, title: "Paste it into the agent") {
                        Text(verbatim: spec.pasteHint).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    SetupStep(n: 3, title: "Check the connection") { status }
                    DisclosureGroup("Set it up by hand", isExpanded: $handOpen) { hand.padding(.top, 6) }
                }
                .padding(.trailing, 4)
            }
            HStack {
                if let url = spec.guideURL { Link("Full setup guide", destination: url).font(.callout) }
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 580, height: 600)
        .task { await watch() }
    }

    @ViewBuilder private var status: some View {
        if let connected {
            Label {
                Text("Connected. Last call: \(connected.lastCall) · \(ConnectedAgents.display(connected.lastSeen))")
            } icon: { Image(systemName: "checkmark.circle.fill").foregroundStyle(.green) }
        } else if spec.detects {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for \(spec.name) to call OpenSkydive… This turns green after its first observe or act.")
                    .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            Text("Ask \(spec.name) to look at an app, for example: \"Use OpenSkydive to read what Calculator shows.\" Its calls then appear under Connected agents.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var hand: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(spec.hand.enumerated()), id: \.offset) { i, line in
                Text(verbatim: "\(i + 1). \(line)").fixedSize(horizontal: false, vertical: true)
                if i == 0, let snippet = spec.snippet {
                    SnippetBox(text: snippet, maxHeight: 150)
                    CopyButton(text: snippet).controlSize(.small)
                }
            }
        }
        .font(.callout)
    }


    /// Reads the log every two seconds while the sheet is open, until the agent has called.
    private func watch() async {
        guard spec.detects else { return }
        while !Task.isCancelled {
            let seen = await Task.detached { ConnectedAgents.load() }.value
            if let hit = seen.first(where: { spec.matches($0.client) }) { connected = hit }
            try? await Task.sleep(for: .seconds(2))
        }
    }
}
