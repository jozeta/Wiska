import AppKit
import Core
import Testing
@testable import Injection

/// Secure input (a password field) is system-wide: one app turning it on must not stop Wiska
/// typing into every other app. Only the field being typed into decides.
struct SecureInputTests {
    private let names: [pid_t: String] = [10: "Microsoft Edge", 20: "Visual Studio Code"]
    private func decide(enabled: Bool = true, focusedIsSecure: Bool?, front: pid_t?, holder: pid_t?) -> SecureInputBlock? {
        SecureInput.decide(enabled: enabled, focusedIsSecure: focusedIsSecure, frontPID: front, holderPID: holder,
                           appName: { names[$0] })
    }

    @Test func aPasswordFieldInFrontBlocksAndNamesItsApp() {
        #expect(decide(focusedIsSecure: true, front: 10, holder: 10) == SecureInputBlock(app: "Microsoft Edge"))
        #expect(decide(enabled: false, focusedIsSecure: true, front: 10, holder: nil) == SecureInputBlock(app: "Microsoft Edge"))
    }

    /// The bug: Edge's password field held secure input, and dictation into VS Code was refused.
    @Test func anotherAppsPasswordFieldDoesNotBlock() {
        #expect(decide(focusedIsSecure: false, front: 20, holder: 10) == nil)
        #expect(decide(focusedIsSecure: nil, front: 20, holder: 10) == nil)
    }

    /// The focused field is the precise answer: the address bar of the app holding secure input is fine.
    @Test func aNormalFieldInTheHoldingAppDoesNotBlock() {
        #expect(decide(focusedIsSecure: false, front: 10, holder: 10) == nil)
    }

    /// Accessibility couldn't answer: fall back to the holder, and refuse when nothing is known.
    @Test func withoutAccessibilityTheHolderDecides() {
        #expect(decide(focusedIsSecure: nil, front: 10, holder: 10) == SecureInputBlock(app: "Microsoft Edge"))
        #expect(decide(focusedIsSecure: nil, front: 20, holder: nil) == SecureInputBlock(app: nil))
        #expect(decide(enabled: false, focusedIsSecure: nil, front: 20, holder: nil) == nil)
    }

    /// Text that couldn't be typed into a password field goes to the clipboard marked concealed,
    /// so clipboard managers don't keep it.
    @MainActor @Test func aConcealedCopyIsMarkedForClipboardManagers() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        try await ClipboardCopier(pasteboard: pasteboard, concealed: true).inject("secret")
        #expect(pasteboard.string(forType: .string) == "secret")
        #expect(pasteboard.types?.contains(PasteboardInjector.concealedType) == true)
        #expect(pasteboard.types?.contains(PasteboardInjector.transientType) == true)
        try await ClipboardCopier(pasteboard: pasteboard).inject("plain")
        #expect(pasteboard.types?.contains(PasteboardInjector.concealedType) == false)
    }

    /// Text meant for a password field doesn't stay on the clipboard: it's cleared after a while,
    /// unless the user copied something else meanwhile.
    @MainActor @Test func aConcealedCopyIsClearedLater() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        try await ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(50)).inject("secret")
        try await waitFor { pasteboard.string(forType: .string) == nil }
        #expect(pasteboard.string(forType: .string) == nil)

        try await ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(50)).inject("secret")
        pasteboard.clearContents()
        pasteboard.setString("the user's", forType: .string)
        try await Task.sleep(for: .milliseconds(300))
        #expect(pasteboard.string(forType: .string) == "the user's")
    }

    private func waitFor(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !(await condition()), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    }
}
