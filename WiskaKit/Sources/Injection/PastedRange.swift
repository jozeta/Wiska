import Foundation

/// Where the text Wiska just pasted sits in a field: right before the cursor, unchanged.
/// "Replace with what I said" selects only that range, so it never edits text the user changed.
public enum PastedRange {
    /// The UTF-16 range of `pasted` when it ends exactly at `caret` in `value`; nil otherwise.
    /// Line breaks match whichever form the field keeps ("\n", "\r" or "\r\n").
    public static func range(of pasted: String, endingAt caret: Int, in value: String) -> NSRange? {
        let field = value as NSString
        guard !pasted.isEmpty, caret >= 0, caret <= field.length else { return nil }
        let wanted = normalized(pasted)
        // Walk back from the caret until the normalized text is as long as what was pasted.
        var start = caret
        while start > 0 {
            start -= 1
            let candidate = field.substring(with: NSRange(location: start, length: caret - start))
            let normal = normalized(candidate)
            if normal == wanted { return NSRange(location: start, length: caret - start) }
            if (normal as NSString).length > (wanted as NSString).length + 1 { break }
        }
        return nil
    }

    /// The selected text reads exactly as what was pasted (line breaks in any form).
    public static func isPasted(_ selected: String?, pasted: String) -> Bool {
        guard let selected else { return false }
        return normalized(selected) == normalized(pasted)
    }

    private static func normalized(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }
}
