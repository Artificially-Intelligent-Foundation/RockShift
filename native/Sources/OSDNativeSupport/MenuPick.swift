import Foundation

/// The menu item an option names: its exact title first, then the same title ignoring case and
/// surrounding spaces, then the one title that starts with it, then the one title that contains it.
/// Ambiguous or missing: nil, so nothing is pressed on a guess.
public enum MenuPick {
    public static func index(of option: String, in titles: [String]) -> Int? {
        let want = norm(option)
        guard !want.isEmpty else { return nil }
        if let i = titles.firstIndex(of: option) { return i }
        let normed = titles.map(norm)
        if let i = normed.firstIndex(of: want) { return i }
        for test in [{ (t: String) in t.hasPrefix(want) }, { (t: String) in t.contains(want) }] {
            let hits = normed.indices.filter { !normed[$0].isEmpty && test(normed[$0]) }
            if hits.count == 1 { return hits[0] }
            if hits.count > 1 { return nil }
        }
        return nil
    }

    static func norm(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "…", with: "...").lowercased()
    }
}
