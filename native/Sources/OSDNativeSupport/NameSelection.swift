import Foundation

/// A file name being edited selects its stem only ("IMG_0412" of "IMG_0412.jpg"), so typing the
/// whole new name "trip-1.jpg" left "trip-1.jpg.jpg" behind. When the selection is exactly the stem
/// of a name with an extension and the typed text (up to its first line or tab break) ends with that
/// same extension, the typed text is a whole file name: the whole value is selected first.
public enum NameSelection {
    /// True when the whole value should be selected before typing. Ranges are in UTF-16 units.
    public static func selectWhole(value: String, selectedLocation: Int, selectedLength: Int, typed: String) -> Bool {
        let v = value as NSString
        let dot = v.range(of: ".", options: .backwards)
        guard dot.location != NSNotFound, dot.location > 0, dot.location < v.length - 1 else { return false }
        guard selectedLocation == 0, selectedLength == dot.location else { return false }
        let ext = v.substring(from: dot.location).lowercased() // ".jpg"
        let first = typed.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\t" }).first.map(String.init) ?? ""
        return first.lowercased().hasSuffix(ext) && first.count > ext.count
    }
}
