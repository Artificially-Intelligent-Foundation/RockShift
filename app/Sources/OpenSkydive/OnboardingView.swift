// First-run onboarding: five pages under pager dashes on a dark, warm stage, the same flow as Windows
// (app-win Onboarding/OnboardingWindow.cs): what OpenSkydive does (OnboardingWelcome), sign in for the free
// trial (OnboardingAccount), the macOS approvals (OnboardingPermissions), a first task by voice
// (OnboardingVoice) and the keys that call it (OnboardingShortcuts). Connecting an MCP agent is an advanced
// link on the last page, not a step.
import SwiftUI

struct OnboardingView: View {
    static let pageCount = 5
    enum Page {
        static let welcome = 0, account = 1, permissions = 2, voice = 3, shortcuts = 4
    }
    var onFinish: () -> Void
    /// Ends onboarding and opens Settings on a pane (a plan to choose, the MCP agents).
    var openSettings: (SettingsPane) -> Void
    @State private var page: Int
    @StateObject private var status = PermissionStatus()
    @ObservedObject private var settings = AppSettings.shared

    init(startPage: Int = 0, onFinish: @escaping () -> Void, openSettings: @escaping (SettingsPane) -> Void = { _ in }) {
        self.onFinish = onFinish
        self.openSettings = openSettings
        _page = State(initialValue: min(max(0, startPage), Self.pageCount - 1))
    }

    var body: some View {
        ZStack(alignment: .top) {
            OnboardingBackdrop(page: page)
            Group {
                switch page {
                case Page.welcome: WelcomePage(next: next)
                case Page.account: AccountPage(next: next, choosePlan: { openSettings(.account) })
                case Page.permissions: PermissionsPage(status: status, next: next)
                case Page.voice:
                    VoicePage(settings: settings, signIn: { go(Page.account) }, permissions: { go(Page.permissions) }, next: next)
                default: ShortcutsPage(settings: settings, finish: onFinish, connectAgent: { openSettings(.agents) })
                }
            }
            .id(page)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(x: 48)),
                                    removal: .opacity.combined(with: .offset(x: -48))))
            PagerDashes(count: Self.pageCount, page: $page).padding(.top, 18)
        }
        .frame(width: Onb.size.width, height: Onb.size.height)
        .environment(\.colorScheme, .dark)
        .onAppear { status.start() }
        .onDisappear { status.stop() }
        .onChange(of: page) { _, next in
            if !settings.onboardingDone { settings.onboardingPage = next }
        }
    }

    private func next() { go(min(page + 1, Self.pageCount - 1)) }

    private func go(_ target: Int) {
        withAnimation(.easeInOut(duration: 0.45)) { page = target }
    }
}
