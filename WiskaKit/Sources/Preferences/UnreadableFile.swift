import Foundation

/// What to do with a settings file Wiska couldn't read: never overwrite it, keep it for the user.
enum UnreadableFile {
    /// Moves `url` aside as `<name>.corrupt-<date>-<random>.json` next to it, so an earlier backup is never
    /// replaced. nil when it couldn't be moved: the caller must then not save over the original.
    static func setAside(_ url: URL, as name: String) -> URL? {
        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true))
            .replacingOccurrences(of: ":", with: "-")
        // The date for people, a short random suffix so two in the same instant never collide.
        let suffix = UUID().uuidString.prefix(6)
        let aside = url.deletingLastPathComponent().appendingPathComponent("\(name).corrupt-\(stamp)-\(suffix).json")
        do {
            try FileManager.default.moveItem(at: url, to: aside)
            return aside
        } catch {
            return nil
        }
    }
}
