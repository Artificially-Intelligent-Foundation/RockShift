// openskydive://set: the agents' change_settings tool (src/agent/appsettings.js) changes the app's own
// settings in place, the same values the Settings window holds:
//   language=system|en|zh-Hans|zh-Hant   interface language (system follows macOS)
//   showInDock|keepFocusInHUD|listenOnOpen|voiceRewrite=true|false
//   speechLanguage=zh-CN|en-US|…|""      voice input language ("" is automatic)
// A new interface language needs a relaunch: the app waits until the command bar's task has ended and
// its answer has been on screen for a moment, then relaunches with the bar open.
import AppKit
import Combine

@MainActor
enum SettingsLink {
    private static var waitForIdle: AnyCancellable?
    private static let answerOnScreen: TimeInterval = 4

    /// Applies the link to `settings`; a changed language relaunches once `model` is idle.
    static func apply(_ url: URL, to settings: AppSettings, model: HUDModel) {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        var changed = false
        for item in items {
            guard let value = item.value else { continue }
            let flag = value == "true" ? true : value == "false" ? false : nil
            switch (item.name, flag) {
            case ("language", _):
                guard let language = AppLanguage(rawValue: value == "system" ? "" : value) else { return reject(url) }
                AppLanguage.choose(language)
                if language.table != AppLanguage.running { relaunchWhenIdle(model) }
            case ("showInDock", let on?): settings.showInDock = on
            case ("keepFocusInHUD", let on?): settings.keepFocusInHUD = on
            case ("listenOnOpen", let on?): settings.listenOnOpen = on
            case ("voiceRewrite", let on?): settings.voiceRewrite = on
            case ("speechLanguage", _): settings.speechLanguage = value
            default: return reject(url)
            }
            changed = true
        }
        if !changed { reject(url) }
    }

    private static func reject(_ url: URL) { NSLog("OpenSkydive: unusable link \(url)") }

    /// The task that asked is still running when the link arrives: relaunching then would drop its
    /// answer. Wait for the run to end and for its answer to be read, then relaunch with the bar open.
    private static func relaunchWhenIdle(_ model: HUDModel) {
        waitForIdle = model.$phase
            .map { $0 != .running && $0 != .queued }
            .removeDuplicates()
            .debounce(for: .seconds(answerOnScreen), scheduler: RunLoop.main)
            .filter { $0 }
            .first()
            .sink { _ in
                waitForIdle = nil
                // The choice may have been undone meanwhile (Settings, another link).
                if AppLanguage.chosen.table != AppLanguage.running { AppLanguage.relaunch(showing: "hud") }
            }
    }
}
