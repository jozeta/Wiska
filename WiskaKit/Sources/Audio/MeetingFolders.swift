import Foundation

/// Where a meeting's raw audio lives while it's recorded and transcribed: a `Wiska-meeting-…`
/// folder in the temporary directory. Recorded calls must not outlive Wiska: the sweep removes
/// every such folder at quit and, for a crash or a forced quit, at the next launch.
public enum MeetingFolders {
    public static let prefix = "Wiska-meeting-"

    public static func make(in directory: URL = FileManager.default.temporaryDirectory) throws -> URL {
        let folder = directory.appendingPathComponent(prefix + UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// Removes every meeting folder in `directory`; returns how many went.
    @discardableResult
    public static func sweep(in directory: URL = FileManager.default.temporaryDirectory) -> Int {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: directory.path) else { return 0 }
        var removed = 0
        for name in names where name.hasPrefix(prefix) {
            let url = directory.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if (try? manager.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}
