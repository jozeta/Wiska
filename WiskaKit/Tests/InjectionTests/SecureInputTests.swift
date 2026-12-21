import AppKit
import Core
import Testing
@testable import Injection

/// Secure input (a password field) is system-wide: one app turning it on must not stop Wiska
/// typing into every other app. Only the field being typed into decides.
struct SecureInputTests {
    private let names: [pid_t: String] = [10: "Microsoft Edge", 20: "Visual Studio Code", 30: "Terminal"]
    private func decide(enabled: Bool = true, focusedIsSecure: Bool?, front: pid_t?, holder: pid_t?,
                        frontIsTerminal: Bool = false) -> SecureInputBlock? {
        SecureInput.decide(enabled: enabled, focusedIsSecure: focusedIsSecure, frontPID: front, holderPID: holder,
                           frontIsTerminal: frontIsTerminal, appName: { names[$0] })
    }

    /// A terminal's password prompt (`sudo`) is plain text to Accessibility, and macOS names only the
    /// latest app to turn secure input on: with it on, a terminal in front is refused, whoever is named.
    @Test func aTerminalInFrontBlocksWhileSecureInputIsOn() {
        #expect(decide(focusedIsSecure: false, front: 30, holder: 10, frontIsTerminal: true)
            == SecureInputBlock(app: "Terminal"))
        #expect(decide(enabled: false, focusedIsSecure: false, front: 30, holder: nil, frontIsTerminal: true) == nil)
        #expect(SecureInput.isTerminal("com.apple.Terminal") && SecureInput.isTerminal("com.googlecode.iterm2"))
        #expect(!SecureInput.isTerminal("com.microsoft.VSCode"))
    }

    @Test func aPasswordFieldInFrontBlocksAndNamesItsApp() {
        #expect(decide(focusedIsSecure: true, front: 10, holder: 10) == SecureInputBlock(app: "Microsoft Edge"))
        #expect(decide(enabled: false, focusedIsSecure: true, front: 10, holder: nil) == SecureInputBlock(app: "Microsoft Edge"))
    }

    /// The bug: Edge's password field held secure input, and dictation into VS Code was refused.
    @Test func anotherAppsPasswordFieldDoesNotBlock() {
        #expect(decide(focusedIsSecure: false, front: 20, holder: 10) == nil)
    }

    /// macOS names only the latest app to turn secure input on; the app in front may have it on
    /// too. A field Accessibility can't see into (a web view without its tree yet) might be its
    /// password field: refuse.
    @Test func aFieldAccessibilityCantSeeBlocks() {
        #expect(decide(focusedIsSecure: nil, front: 20, holder: 10) == SecureInputBlock(app: "Visual Studio Code", certain: false))
        #expect(decide(enabled: false, focusedIsSecure: nil, front: 20, holder: 10) == nil)
    }

    /// The app holding secure input is in front: refuse, whatever field Accessibility reports.
    /// A `sudo` prompt in Terminal is a plain text area to Accessibility, but it is a password.
    @Test func theHoldingAppInFrontBlocksWhateverTheFieldSays() {
        #expect(decide(focusedIsSecure: false, front: 10, holder: 10) == SecureInputBlock(app: "Microsoft Edge"))
        #expect(decide(focusedIsSecure: nil, front: 10, holder: 10) == SecureInputBlock(app: "Microsoft Edge"))
    }

    /// Nothing known about who holds it: stay safe and refuse.
    @Test func anUnknownHolderBlocks() {
        #expect(decide(focusedIsSecure: nil, front: 20, holder: nil) == SecureInputBlock(app: "Visual Studio Code", certain: false))
        #expect(decide(focusedIsSecure: false, front: 20, holder: nil) == SecureInputBlock(app: nil, certain: false))
        #expect(decide(focusedIsSecure: nil, front: nil, holder: 10) == SecureInputBlock(app: "Microsoft Edge", certain: false))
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

    /// Two refusals in a row: the user's own clipboard comes back, never the first secret.
    @MainActor @Test func twoConcealedCopiesRestoreTheUsersClipboard() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("the user's", forType: .string)
        let copier = ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(100))
        try await copier.inject("first secret")
        try await copier.inject("second secret")
        try await waitFor { pasteboard.string(forType: .string) != "second secret" }
        try await Task.sleep(for: .milliseconds(200))
        #expect(pasteboard.string(forType: .string) == "the user's")
    }

    /// The user copied something between two refusals: that newer copy is what comes back.
    @MainActor @Test func aCopyBetweenRefusalsIsWhatComesBack() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("old", forType: .string)
        let copier = ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(100))
        try await copier.inject("first secret")
        pasteboard.clearContents()
        pasteboard.setString("newer", forType: .string)
        try await copier.inject("second secret")
        try await waitFor { pasteboard.string(forType: .string) != "second secret" }
        #expect(pasteboard.string(forType: .string) == "newer")
    }

    /// A normal dictation pasted meanwhile puts our secret back after its own paste (a new change
    /// count): the secret still goes, and the user's clipboard still comes back.
    @MainActor @Test func aPasteInBetweenDoesNotKeepTheSecret() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("the user's", forType: .string)
        try await ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(150)).inject("secret")
        let snapshot = PasteboardSnapshot.capture(pasteboard)   // what PasteboardInjector does around a paste
        pasteboard.clearContents()
        pasteboard.setString("dictated into Slack", forType: .string)
        snapshot.restore(to: pasteboard)
        try await waitFor { pasteboard.string(forType: .string) != "secret" }
        #expect(pasteboard.string(forType: .string) == "the user's")
    }

    /// Quitting within the wait: the user's clipboard comes back at once.
    @MainActor @Test func restoreNowPutsTheUsersClipboardBack() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("the user's", forType: .string)
        let copier = ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .seconds(60))
        try await copier.inject("secret")
        copier.restoreNow()
        #expect(pasteboard.string(forType: .string) == "the user's")
    }

    /// The timer fires while a normal dictation is being pasted (Wiska's own transient item is on
    /// the clipboard, and the paste will put the secret back): it waits for the paste to finish.
    @MainActor @Test func aPasteInProgressWhenTimeIsUpIsWaitedFor() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        pasteboard.setString("the user's", forType: .string)
        let copier = ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .milliseconds(100),
                                     pasteWait: .milliseconds(50))
        try await copier.inject("secret")
        let snapshot = PasteboardSnapshot.capture(pasteboard)
        let paste = NSPasteboardItem()
        paste.setString("dictated into Slack", forType: .string)
        paste.setData(Data(), forType: PasteboardInjector.transientType)
        pasteboard.clearContents()
        pasteboard.writeObjects([paste])
        try await Task.sleep(for: .milliseconds(250))   // time is up meanwhile
        snapshot.restore(to: pasteboard)                 // the paste puts the secret back
        try await waitFor { pasteboard.string(forType: .string) == "the user's" }
        #expect(pasteboard.string(forType: .string) == "the user's")
    }

    /// A paste within the minute snapshots our concealed copy and puts it back: still host-only,
    /// so the restore doesn't hand it to Universal Clipboard.
    @MainActor @Test func aRestoredConcealedCopyStaysOnThisMac() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        try await ClipboardCopier(pasteboard: pasteboard, concealed: true).inject("secret")
        #expect(PasteboardSnapshot.capture(pasteboard).isConcealed)
        pasteboard.clearContents()
        pasteboard.setString("plain", forType: .string)
        #expect(!PasteboardSnapshot.capture(pasteboard).isConcealed)
    }

    /// The user's earlier clipboard was itself concealed (a password manager's copy, which that
    /// manager clears on its own timer): it isn't put back, the clipboard is emptied instead.
    @MainActor @Test func anEarlierConcealedClipboardIsNotPutBack() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        let managers = NSPasteboardItem()
        managers.setString("manager's password", forType: .string)
        managers.setData(Data(), forType: PasteboardInjector.concealedType)
        pasteboard.clearContents()
        pasteboard.writeObjects([managers])
        let copier = ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .seconds(60))
        try await copier.inject("secret")
        copier.restoreNow()
        #expect(pasteboard.string(forType: .string) == nil)
    }

    /// Wiska crashed within the minute: at the next launch its own leftover copy goes (and only it).
    @MainActor @Test func aLeftoverCopyIsClearedAtLaunch() async throws {
        let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))
        try await ClipboardCopier(pasteboard: pasteboard, concealed: true, clearAfter: .seconds(60)).inject("secret")
        ClipboardCopier.clearLeftover(in: pasteboard)
        #expect(pasteboard.string(forType: .string) == nil)

        let managers = NSPasteboardItem()
        managers.setString("manager's password", forType: .string)
        managers.setData(Data(), forType: PasteboardInjector.concealedType)
        pasteboard.clearContents()
        pasteboard.writeObjects([managers])
        ClipboardCopier.clearLeftover(in: pasteboard)
        #expect(pasteboard.string(forType: .string) == "manager's password")
    }

    private func waitFor(_ condition: @MainActor () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(5)
        while !(await condition()), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    }
}
