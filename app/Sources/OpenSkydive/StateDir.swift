// The service's state folder, found by the same rule as src/platform/statedir.js and the native helper:
// ~/.local/state/openskydive, or Application Support when that cannot be created or written (a root-owned
// ~/.local, or a file where the folder should be). OPENSKYDIVE_LOG_DIR overrides it, as in the service.
import Foundation

enum StateDir {
    static let url: URL = {
        if let dir = ProcessInfo.processInfo.environment["OPENSKYDIVE_LOG_DIR"] { return URL(fileURLWithPath: dir) }
        let home = FileManager.default.homeDirectoryForCurrentUser
        let candidates = [home.appendingPathComponent(".local/state/openskydive"),
                          home.appendingPathComponent("Library/Application Support/OpenSkydive/state")]
        let fm = FileManager.default
        for dir in candidates {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: dir.path, isDirectory: &isDir), isDir.boolValue, fm.isWritableFile(atPath: dir.path) { return dir }
        }
        return candidates[0]
    }()
}
