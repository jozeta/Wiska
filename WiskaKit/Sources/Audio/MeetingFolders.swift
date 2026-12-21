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

    /// Whether a Wiska with this id is running: a process with that id and our name (a Debug build
    /// and the installed copy share it). A crashed Wiska's id reused by another program doesn't
    /// count, or that program would keep the recorded call for as long as it runs.
    public static func isRunning(_ pid: pid_t) -> Bool {
        guard let name = processName(pid) else { return false }
        return name == processName(getpid())
    }

    private static func processName(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(MAXCOMLEN) * 2 + 1)
        guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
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
            // Our own id is never another live Wiska: at launch it's a crashed run's (the id came
            // back after a reboot), at quit it's ours to remove.
            if let pid = owner(of: name), pid != own, pid != getpid(), isRunning(pid) { continue }
            let url = directory.appendingPathComponent(name)
            var isDirectory: ObjCBool = false
            guard manager.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else { continue }
            if (try? manager.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }
}
