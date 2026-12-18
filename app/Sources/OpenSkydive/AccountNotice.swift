// One-time notices from OpenSkydive (docs/account.md "Notices"): the account server holds a short message for
// one account (credits added, a question from support), the service pulls it with the account, and this window
// shows it once, in the interface language, then marks it seen. "Chat with support" opens the support window.
import AppKit
import SwiftUI

struct AccountNotice: Decodable, Equatable, Identifiable {
    struct Text: Decodable, Equatable { let title: String?; let body: String }
    let id: String
    let kind: String?
    let texts: [String: Text]
    let action: String?
    let createdAt: String?

    /// The text for the interface language: Traditional Chinese, Simplified Chinese or English, then any.
    var text: Text? {
        let lang = AppLanguage.locale.identifier
        let wanted = lang.hasPrefix("zh-Hant") || lang.hasPrefix("zh-TW") || lang.hasPrefix("zh-HK") ? ["zh-TW", "zh-CN"]
            : lang.hasPrefix("zh") ? ["zh-CN", "zh-TW"] : ["en"]
        for key in wanted + ["en", "zh-CN"] { if let t = texts[key] { return t } }
        return texts.values.first
    }
}

@MainActor
final class NoticeCenter {
    static let shared = NoticeCenter()
    private var client: AccountClient?
    private var window: NSWindow?
    private var poll: Task<Void, Never>?

    /// Looks for a notice 20 s after launch, then every 5 minutes (the service pulls new ones as often).
    func start(base: URL) {
        client = AccountClient(base: base)
        poll?.cancel()
        poll = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            while !Task.isCancelled {
                await self?.check()
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    func check(activate: Bool = true) async {
        guard window == nil, let client, let s = try? await client.status(), s.signedIn,
              let notice = s.notices?.first(where: { $0.text != nil }) else { return }
        show(notice, activate: activate)
    }

    func show(_ notice: AccountNotice, activate: Bool = true) {
        let view = NoticeView(notice: notice) { [weak self] support in self?.close(notice, support: support) }
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: NSSize(width: 420, height: 220)),
                         styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = String(ui: "Message from OpenSkydive")
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: LocalizedRoot { view })
        w.setContentSize(w.contentView?.fittingSize ?? w.frame.size)
        w.center()
        window = w
        if activate { NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil) } else { w.orderFrontRegardless() }
    }

    /// Marks the notice seen before anything else, so it never shows twice, then opens the support chat if asked.
    private func close(_ notice: AccountNotice, support: Bool) {
        window?.close()
        window = nil
        if let client { Task { _ = try? await client.noticeSeen(notice.id) } }
        if support { SupportWindow.shared.show() }
    }
}

struct NoticeView: View {
    let notice: AccountNotice
    let done: (_ support: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36)
                Text(verbatim: notice.text?.title ?? "OpenSkydive").font(.title3.bold())
            }
            Text(verbatim: notice.text?.body ?? "").fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                if notice.action == "support_chat" {
                    Button("Later") { done(false) }.keyboardShortcut(.cancelAction)
                    Button("Chat with support") { done(true) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                } else {
                    Button("OK") { done(false) }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .padding(.top, 8)
        .frame(width: 420, alignment: .leading)
    }
}
