import CoreGraphics
import Testing
@testable import Injection

/// ⌘V/⌘C must use whichever key types "v"/"c" in the current layout (on Dvorak, key 9 is "k").
/// The layout is injected: these tests must not depend on the machine's own keyboard.
struct LayoutKeyCodeTests {
    /// US QWERTY's bottom row as UCKeyTranslate reports it with ⌘ held.
    static let qwerty: [CGKeyCode: String] = [6: "z", 7: "x", 8: "c", 9: "v", 11: "b", 40: "k", 38: "j"]
    /// US Dvorak: the same physical keys type other letters.
    static let dvorak: [CGKeyCode: String] = [6: ";", 7: "q", 8: "j", 9: "k", 11: "x", 34: "c", 47: "v"]

    @Test func qwertyUsesTheUsualKeys() {
        #expect(LayoutKeyCode.find("v", fallback: 9, translate: { Self.qwerty[$0] }) == 9)
        #expect(LayoutKeyCode.find("c", fallback: 8, translate: { Self.qwerty[$0] }) == 8)
    }

    @Test func dvorakUsesTheKeysThatTypeTheLetters() {
        #expect(LayoutKeyCode.find("v", fallback: 9, translate: { Self.dvorak[$0] }) == 47)
        #expect(LayoutKeyCode.find("c", fallback: 8, translate: { Self.dvorak[$0] }) == 34)
    }

    @Test func uppercaseOutputStillMatches() {
        #expect(LayoutKeyCode.find("v", fallback: 9, translate: { $0 == 20 ? "V" : nil }) == 20)
    }

    /// A layout without Latin letters (or no layout data at all): the physical V/C keys.
    @Test func noMatchFallsBack() {
        #expect(LayoutKeyCode.find("v", fallback: 9, translate: { _ in "д" }) == 9)
        #expect(LayoutKeyCode.find("c", fallback: 8, translate: { _ in nil }) == 8)
    }

    @MainActor @Test func theCurrentLayoutAlwaysGivesAKeyCode() {
        // Whatever this Mac's layout is, the lookup answers with a real key code.
        #expect(LayoutKeyCode.current("v", fallback: 9) < 128)
    }
}
