// First-run setup: one card per macOS approval with its live status, a dashed tile that can be
// dragged into a System Settings list, and Done.
import SwiftUI

struct OnboardingView: View {
    var onFinish: () -> Void
    @StateObject private var status = PermissionStatus()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            VStack(spacing: 10) {
                ForEach(Permission.allCases) { PermissionCard(permission: $0, granted: status.granted[$0] == true) }
            }
            dropHint
            Spacer(minLength: 0)
            footer
        }
        .padding(.horizontal, 32)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(width: 560, height: 640)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            BrandBadge(size: 56)
            Text("Give OpenSkydive a hand").font(.system(size: 26, weight: .bold))
            Text("Three macOS approvals let it see, click and listen while it works in the background. You can take them back any time in System Settings.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var dropHint: some View {
        HStack(spacing: 14) {
            Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Not in the list?").font(.system(size: 13, weight: .semibold))
                Text("Drag this tile into the app list that System Settings shows, then switch it on.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
            AppTile()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                .foregroundStyle(.tertiary)
        )
    }

    private var remaining: Int { Permission.allCases.filter { status.granted[$0] != true }.count }

    private var footer: some View {
        HStack {
            Text(remaining == 0 ? "All set." : "\(remaining) \(remaining == 1 ? "approval" : "approvals") left")
                .font(.system(size: 12)).foregroundStyle(.secondary)
            Spacer()
            Button(status.allGranted ? "Done" : "Finish later", action: onFinish)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
    }
}

struct PermissionCard: View {
    let permission: Permission
    let granted: Bool

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: permission.symbol)
                .font(.system(size: 18, weight: .semibold))
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.accentColor.opacity(0.16)))
            VStack(alignment: .leading, spacing: 3) {
                Text(permission.title).font(.system(size: 14, weight: .semibold))
                Text(permission.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            if granted {
                Label("Granted", systemImage: "checkmark.circle.fill")
                    .labelStyle(.titleAndIcon)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.green)
            } else {
                Button("Grant…") { permission.request() }
                    .controlSize(.regular)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.05)))
    }
}

/// The app bundle as a draggable tile; dropping it on a System Settings privacy list adds the app.
struct AppTile: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 28, height: 28)
            Text("OpenSkydive").font(.system(size: 13, weight: .semibold))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.12)))
        .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
        .help("Drag into the list in System Settings")
    }
}
