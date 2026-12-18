// Non-intrusive floating notification card shown near the top-right when an update is available or ready.
// Never steals keyboard focus; dismissible with "Later" and offers "Update & Restart" or "Download".
import AppKit
import SwiftUI

@MainActor
final class UpdateBanner {
    static let shared = UpdateBanner()
    private var panel: NSPanel?

    func show(updater: UpdateCheck) {
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 340, height: 112),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.level = .floating
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            p.hidesOnDeactivate = false
            p.isMovableByWindowBackground = true
            p.contentView = NSHostingView(rootView: LocalizedRoot {
                UpdateBannerView(updater: updater, onDismiss: { [weak self] in self?.dismiss() })
            })
            panel = p
        }
        guard let p = panel else { return }
        positionTopRight(p)
        p.orderFrontRegardless()
    }

    func dismiss() {
        panel?.orderOut(nil)
    }

    private func positionTopRight(_ p: NSPanel) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let vf = screen.visibleFrame
        let size = p.contentView?.fittingSize ?? NSSize(width: 340, height: 112)
        let w = max(340, size.width)
        let h = max(108, size.height)
        p.setFrame(NSRect(x: vf.maxX - w - 16, y: vf.maxY - h - 14, width: w, height: h), display: true)
    }
}

private struct UpdateBannerView: View {
    @ObservedObject var updater: UpdateCheck
    var onDismiss: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(alignment: .top, spacing: 12) {
            AppIconTile(size: 40)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    Button("Later", action: onDismiss)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    if let action = primaryAction {
                        Button(action.label) { action.run() }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                            .disabled(action.disabled)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(width: 340, alignment: .leading)
        .darkGlass(in: shape)
    }

    private var title: String {
        switch updater.state {
        case .ready: return String(ui: "Update Ready")
        case .available: return String(ui: "Update Available")
        case .downloading: return String(ui: "Downloading Update…")
        case .verifying: return String(ui: "Verifying Update…")
        case .installing: return String(ui: "Installing Update…")
        case .failed: return String(ui: "Update Failed")
        case .upToDate: return String(ui: "OpenSkydive is up to date")
        }
    }

    private var subtitle: String {
        switch updater.state {
        case .ready(let r, _):
            return String(ui: "OpenSkydive v\(r.version) is ready to install.")
        case .available(let r):
            return String(ui: "OpenSkydive v\(r.version) is available.")
        case .downloading(let r, let p):
            return String(ui: "Downloading v\(r.version) (\(Int((p * 100).rounded()))%)…")
        case .verifying(let r):
            return String(ui: "Verifying OpenSkydive v\(r.version)…")
        case .installing(let r):
            return String(ui: "Restarting into v\(r.version)…")
        case .failed(_, let msg):
            return msg
        case .upToDate:
            return String(ui: "Version \(UpdateCheck.current) is the newest release.")
        }
    }

    private var primaryAction: (label: String, disabled: Bool, run: () -> Void)? {
        switch updater.state {
        case .ready:
            return (String(ui: "Update & Restart"), false, { updater.installAndRestart() })
        case .available(let r):
            return (String(ui: "Download Update"), false, { updater.startDownload(r) })
        case .downloading, .verifying, .installing:
            return (String(ui: "Installing…"), true, {})
        case .failed(let r, _):
            if let r { return (String(ui: "Retry"), false, { updater.startDownload(r) }) }
            return nil
        case .upToDate:
            return nil
        }
    }
}
