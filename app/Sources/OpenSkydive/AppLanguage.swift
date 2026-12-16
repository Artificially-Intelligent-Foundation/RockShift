// Interface language. The strings live in Contents/Resources/<lang>.lproj/Localizable.strings
// (app/Resources, copied by build.sh); English text is the key, so English needs no table entry.
// SwiftUI literals (Text("…"), Button("…"), .help("…")) are looked up there by themselves; AppKit titles and
// strings built in code go through String(localized:) or `localizedLookup`.
// The language follows macOS unless Settings picks one: that writes AppleLanguages to the app's own
// defaults, which macOS reads at launch, so the choice applies after a relaunch.
import AppKit
import SwiftUI

/// A key known only at run time (a service state, a step action, a model kind), looked up in Runtime.strings
/// because the compiler cannot list it; a key the table lacks comes back unchanged.
func localizedLookup(_ key: String) -> String {
    Bundle.main.localizedString(forKey: key, value: key, table: "Runtime")
}

enum AppLanguage: String, CaseIterable, Identifiable {
    case system = ""
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"

    var id: String { rawValue }

    /// Language names are written in their own language, as macOS lists them.
    var title: String {
        switch self {
        case .system: return String(localized: "Same as macOS")
        case .english: return "English"
        case .simplifiedChinese: return "简体中文"
        case .traditionalChinese: return "繁體中文"
        }
    }

    private static let key = "AppleLanguages"

    /// The choice saved in the app's own defaults (not the global list macOS keeps).
    static var chosen: AppLanguage {
        guard let id = Bundle.main.bundleIdentifier,
              let list = UserDefaults.standard.persistentDomain(forName: id)?[key] as? [String],
              let first = list.first else { return .system }
        return allCases.first { $0 != .system && first.hasPrefix($0.rawValue) } ?? .system
    }

    static func choose(_ language: AppLanguage) {
        if language == .system {
            UserDefaults.standard.removeObject(forKey: key)
        } else {
            UserDefaults.standard.set([language.rawValue], forKey: key)
        }
    }

    /// The table the running app uses ("en", "zh-Hans" or "zh-Hant").
    static var running: String { Bundle.main.preferredLocalizations.first ?? "en" }

    /// The table a launch picks with this choice: for `.system`, the first of the macOS language list
    /// (read from the global domain, so an earlier app-only choice does not count) the app has.
    var table: String {
        let wanted = self == .system
            ? CFPreferencesCopyAppValue("AppleLanguages" as CFString, kCFPreferencesAnyApplication) as? [String] ?? []
            : [rawValue]
        return Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: wanted).first ?? "en"
    }

    /// Quits and opens the app again once this process has exited (the new copy hosts the service);
    /// `showing` is a surface the new copy shows at launch (`--show`, such as "hud"), opened in the background.
    static func relaunch(showing surface: String? = nil) {
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", "while kill -0 \(getpid()) 2>/dev/null; do sleep 0.2; done; /usr/bin/open ${1:+-g} \"$0\" ${1:+--args --show \"$1\"}",
                           Bundle.main.bundlePath] + (surface.map { [$0] } ?? [])
        try? shell.run()
        NSApp.terminate(nil)
    }
}

/// Settings › General › App: the interface language, applied when the app relaunches.
struct LanguagePicker: View {
    @State private var choice = AppLanguage.chosen

    var body: some View {
        Picker("Interface language", selection: $choice) {
            ForEach(AppLanguage.allCases) { Text($0.title).tag($0) }
        }
        .onChange(of: choice) { _, value in AppLanguage.choose(value) }
        if choice.table != AppLanguage.running {
            HStack {
                Text("The new language shows after OpenSkydive relaunches.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Relaunch now") { AppLanguage.relaunch() }
            }
        }
    }
}
