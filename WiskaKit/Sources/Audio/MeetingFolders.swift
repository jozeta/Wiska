import Darwin
import Foundation

/// Where a meeting's raw audio lives while it's recorded and transcribed: a
/// `Wiska-meeting-<pid>-<uuid>` folder in the temporary directory, named for the Wiska process that
/// owns it. Recorded calls must not outlive Wiska: the sweep removes our own folders at quit and,
/// for a crash or a forced quit, a dead process's folders at the next launch. Another Wiska that is
/// still running (a Debug build next to the installed copy shares the temporary directory) keeps its own.
public enum MeetingFolders {
    public static let prefix = "Wiska-meeting-"

    public static func make(in directory: URL = FileManager.default.temporaryDirectory,
                            pid: pid_t = getpid()) throws -> URL {
        let folder = directory.appendingPathComponent("\(prefix)\(pid)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The process that owns a meeting folder; nil for a folder from before owners were named.
    public static func owner(of name: String) -> pid_t? {
        guard name.hasPrefix(prefix) else { return nil }
        let rest = name.dropFirst(prefix.count)
        guard let dash = rest.firstIndex(of: "-"), let pid = pid_t(rest[..<dash]), pid > 0,
              UUID(uuidString: String(rest[rest.index(after: dash)...])) != nil else { return nil }
        return pid
    }

    /// Whether a process with this id exists (one of another user's counts too).
    public static func isRunning(_ pid: pid_t) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }

    /// Removes the meeting folders in `directory` whose owner is gone (or unknown), and those of
    /// `removingOwner` (our own, at quit); returns how many went.
    @discardableResult
    public static func sweep(in directory: URL = FileManager.default.temporaryDirectory,
                             removingOwner own: pid_t? = nil,
                             isRunning: (pid_t) -> Bool = MeetingFolders.isRunning) -> Int {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: directory.path) else { return 0 }
        var removed = 0
        for name in names where name.hasPrefix(prefix) {
            if let pid = owner(of: name), pid != own, isRunning(pid) { continue }
            let url = directory.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if (try? manager.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}
