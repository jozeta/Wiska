import Testing
@testable import Hotkey

/// Two shortcuts (Paste Last, Replace with what I said) share the app's Carbon event target:
/// each must answer only its own hot key and pass the other's on.
@MainActor
struct GlobalShortcutTests {
    @Test func eachShortcutHasItsOwnID() {
        let first = GlobalShortcut {}
        let second = GlobalShortcut {}
        #expect(first.hotKeyID != second.hotKeyID)
    }

    @Test func aShortcutHandlesOnlyItsOwnKey() {
        let shortcut = GlobalShortcut {}
        #expect(shortcut.handles(id: shortcut.hotKeyID, signature: GlobalShortcut.signature))
        #expect(!shortcut.handles(id: shortcut.hotKeyID + 1, signature: GlobalShortcut.signature))
        #expect(!shortcut.handles(id: shortcut.hotKeyID, signature: 0))
    }
}
