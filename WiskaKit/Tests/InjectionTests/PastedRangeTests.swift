import Foundation
import Testing
@testable import Injection

/// Finds the pasted text right before the cursor, so "Replace with what I said" only ever
/// selects text Wiska put there and nobody changed since.
struct PastedRangeTests {
    @Test func matchEndingAtTheCaret() {
        let value = "Dear Anna, Hello there."
        let range = PastedRange.range(of: "Hello there.", endingAt: (value as NSString).length, in: value)
        #expect(range == NSRange(location: 11, length: 12))
    }

    @Test func textAfterTheCaretIsIgnored() {
        let value = "Hi. Hello there. And more"
        #expect(PastedRange.range(of: "Hello there.", endingAt: 16, in: value) == NSRange(location: 4, length: 12))
    }

    @Test func editedSinceThePasteIsNoMatch() {
        #expect(PastedRange.range(of: "Hello there.", endingAt: 13, in: "Hello there!!") == nil)
    }

    @Test func caretMovedAwayIsNoMatch() {
        #expect(PastedRange.range(of: "Hello", endingAt: 3, in: "Hello world") == nil)
    }

    @Test func caretBeyondTheTextIsNoMatch() {
        #expect(PastedRange.range(of: "Hello", endingAt: 99, in: "Hello") == nil)
    }

    @Test func emptyPasteIsNoMatch() {
        #expect(PastedRange.range(of: "", endingAt: 5, in: "Hello") == nil)
    }

    @Test func emojiAndLineBreaksCountInUTF16() {
        let pasted = "👍 ok\nbye"
        let value = "x " + pasted
        let range = PastedRange.range(of: pasted, endingAt: (value as NSString).length, in: value)
        #expect(range == NSRange(location: 2, length: (pasted as NSString).length))
    }

    /// After selecting, the selection must read as the pasted text, or nothing is replaced.
    @Test func selectionMatchesOnlyThePastedText() {
        #expect(PastedRange.isPasted("Hello\r\nthere", pasted: "Hello\nthere"))
        #expect(!PastedRange.isPasted("xHello there", pasted: "Hello there"))
        #expect(!PastedRange.isPasted(nil, pasted: "Hello"))
    }

    /// Text fields keep "\r\n" or "\r" in some apps (and AppKit turns "\n" into "\r" in a few).
    @Test func carriageReturnsMatchLineBreaks() {
        let value = "a\rb"
        #expect(PastedRange.range(of: "a\nb", endingAt: 3, in: value) == NSRange(location: 0, length: 3))
    }
}
