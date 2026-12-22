import ApplicationServices
import Foundation

/// Selects the text Wiska just pasted, via Accessibility, so pasting again replaces it
/// ("Replace with what I said"). Selects nothing unless the text right before the cursor is
/// exactly what was pasted and nothing is selected; apps that don't expose their text (most web
/// views, Electron) get nothing selected, and the caller copies instead.
@MainActor
public enum PastedTextSelector {
    /// The selected range, or nil when the text couldn't be found and selected.
    public static func selectPasted(_ pasted: String) -> NSRange? {
        guard let element = AXSelectionReader.focusedElement(),
              let caret = emptySelection(of: element) else { return nil }
        // Read only what can match: the pasted length, plus one for a "\r\n" pair split at the start.
        let wanted = (pasted as NSString).length + pasted.filter { $0 == "\n" || $0 == "\r\n" }.count + 1
        let start = max(0, caret - wanted)
        guard let text = string(of: element, in: NSRange(location: start, length: caret - start)),
              let found = PastedRange.range(of: pasted, endingAt: (text as NSString).length, in: text)
        else { return nil }
        let range = NSRange(location: start + found.location, length: found.length)
        guard select(range, in: element) else { return nil }
        // Some apps accept the call and ignore it, or count characters differently in their value
        // and their selection: only a selection that reads as the pasted text counts.
        guard let now = selectedRange(of: element), now.location == range.location, now.length == range.length,
              PastedRange.isPasted(selectedText(of: element), pasted: pasted)
        else {
            _ = select(NSRange(location: caret, length: 0), in: element)   // as it was
            return nil
        }
        return range
    }

    /// Puts the cursor back at `location` with nothing selected (a replace that couldn't paste).
    public static func placeCaret(at location: Int) {
        guard let element = AXSelectionReader.focusedElement() else { return }
        _ = select(NSRange(location: location, length: 0), in: element)
    }

    private static func select(_ range: NSRange, in element: AXUIElement) -> Bool {
        var cfRange = CFRange(location: range.location, length: range.length)
        guard let value = AXValueCreate(.cfRange, &cfRange) else { return false }
        return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
    }

    private static func selectedRange(of element: AXUIElement) -> CFRange? {
        var rangeValue: CFTypeRef?
        var range = CFRange(location: -1, length: -1)
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &rangeValue) == .success,
              let rangeValue, CFGetTypeID(rangeValue) == AXValueGetTypeID(),
              AXValueGetValue(rangeValue as! AXValue, .cfRange, &range) else { return nil } // swiftlint:disable:this force_cast -- AX returns a CFTypeRef; a CF cast cannot fail
        return range
    }

    private static func selectedText(of element: AXUIElement) -> String? {
        var selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &selected) == .success
        else { return nil }
        return selected as? String
    }

    private static func emptySelection(of element: AXUIElement) -> Int? {
        guard let range = selectedRange(of: element), range.location >= 0, range.length == 0 else { return nil }
        return range.location
    }

    private static func string(of element: AXUIElement, in range: NSRange) -> String? {
        var cfRange = CFRange(location: range.location, length: range.length)
        var part: CFTypeRef?
        if let request = AXValueCreate(.cfRange, &cfRange),
           AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                      request, &part) == .success,
           let text = part as? String {
            return text
        }
        // Apps without ranged reads: cut it from the whole value.
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXValueAttribute as CFString, &value) == .success,
              let whole = value as? NSString, NSMaxRange(range) <= whole.length else { return nil }
        return whole.substring(with: range)
    }
}
