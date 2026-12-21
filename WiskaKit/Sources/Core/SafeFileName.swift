import Foundation

/// A name for a file Wiska writes from a name it was given (by Shortcuts): only the last path
/// component, without separators or control characters, so it can't point anywhere else.
public enum SafeFileName {
    public static let fallback = "audio"

    public static func make(_ given: String) -> String {
        let last = (given as NSString).lastPathComponent
        guard last != "/" else { return fallback }   // the root's last component is itself
        let cleaned = String(last.unicodeScalars.map { scalar in
            scalar == ":" || scalar == "/" || CharacterSet.controlCharacters.contains(scalar) ? "_" : Character(scalar)
        })
        // "." and ".." are paths, and a leading dot hides the file: neither is a usable name.
        guard !cleaned.isEmpty, !cleaned.hasPrefix(".") else { return fallback }
        return cleaned
    }
}
