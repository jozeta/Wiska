import CoreGraphics
import Core

@MainActor
public protocol KeySender {
    func sendPaste() throws
}

/// Posts ⌘V to the frontmost app. Requires Accessibility permission.
/// The key is the one that types "v" (or "c") in the current layout: on Dvorak that isn't the
/// QWERTY position.
public struct CGEventKeySender: KeySender {
    private static let vKeyCode: CGKeyCode = 9   // physical V position (ANSI and Swedish ISO): the fallback
    private static let cKeyCode: CGKeyCode = 8   // physical C position: the fallback

    public init() {}

    public func sendPaste() throws {
        try sendCommand(LayoutKeyCode.current("v", fallback: Self.vKeyCode))
    }

    /// Posts ⌘C (used to read a selection that Accessibility doesn't expose).
    public func sendCopy() throws {
        try sendCommand(LayoutKeyCode.current("c", fallback: Self.cKeyCode))
    }

    private func sendCommand(_ keyCode: CGKeyCode) throws {
        let source = CGEventSource(stateID: .combinedSessionState)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { throw InjectionError.eventCreationFailed }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
    }
}
