import AppKit
import Testing
@testable import Core
@testable import Injection

@MainActor
final class RecordingKeySender: KeySender {
    let pasteboard: NSPasteboard
    var onPaste: (NSPasteboard) -> Void = { _ in }
    private(set) var seenAtPaste: [String?] = []
    private(set) var transientAtPaste: [Bool] = []

    init(pasteboard: NSPasteboard) { self.pasteboard = pasteboard }

    func sendPaste() throws {
        seenAtPaste.append(pasteboard.string(forType: .string))
        transientAtPaste.append(pasteboard.types?.contains(.init("org.nspasteboard.TransientType")) ?? false)
        onPaste(pasteboard)
    }
}

@MainActor
struct PasteboardInjectorTests {
    let pasteboard = NSPasteboard(name: .init("WiskaTests-\(UUID().uuidString)"))

    private func injector(_ sender: RecordingKeySender, secure: Bool = false) -> PasteboardInjector {
        PasteboardInjector(pasteboard: pasteboard, keySender: sender,
                           restoreDelay: .milliseconds(20), secureInput: { secure ? SecureInputBlock(app: "Microsoft Edge") : nil })
    }

    /// The dictation is done the moment ⌘V is sent: restoring the clipboard doesn't hold it up.
    @Test func returnsBeforeRestoring() async throws {
        pasteboard.clearContents()
        pasteboard.setString("previous", forType: .string)
        let paster = PasteboardInjector(pasteboard: pasteboard, keySender: RecordingKeySender(pasteboard: pasteboard),
                                        restoreDelay: .seconds(5), secureInput: { nil })
        let start = ContinuousClock.now
        try await paster.inject("dictated text")
        #expect(ContinuousClock.now - start < .milliseconds(500))
        #expect(pasteboard.string(forType: .string) == "dictated text")
        paster.restorePending()
        #expect(pasteboard.string(forType: .string) == "previous")
    }

    /// A second paste before the first restore: the user's clipboard still comes back, not the first dictation.
    @Test func backToBackPastesKeepTheUsersClipboard() async throws {
        pasteboard.clearContents()
        pasteboard.setString("previous", forType: .string)
        let sender = RecordingKeySender(pasteboard: pasteboard)
        let paster = PasteboardInjector(pasteboard: pasteboard, keySender: sender,
                                        restoreDelay: .seconds(5), secureInput: { nil })
        try await paster.inject("first")
        try await paster.inject("second")
        #expect(sender.seenAtPaste == ["first", "second"])
        paster.restorePending()
        #expect(pasteboard.string(forType: .string) == "previous")
    }

    @Test func pastesTextThenRestoresPreviousClipboard() async throws {
        pasteboard.clearContents()
        pasteboard.setString("previous", forType: .string)
        let sender = RecordingKeySender(pasteboard: pasteboard)

        try await injector(sender).inject("dictated text")

        #expect(sender.seenAtPaste == ["dictated text"])
        #expect(sender.transientAtPaste == [true])
        #expect(await waitUntil { pasteboard.string(forType: .string) == "previous" })
    }

    @Test func skipsRestoreWhenSomethingElseWroteToClipboard() async throws {
        pasteboard.clearContents()
        pasteboard.setString("previous", forType: .string)
        let sender = RecordingKeySender(pasteboard: pasteboard)
        sender.onPaste = { pb in
            pb.clearContents()
            pb.setString("copied by user", forType: .string)
        }

        let paster = injector(sender)
        try await paster.inject("dictated text")
        // Run the restore now instead of waiting for its timer: it must see the change and skip.
        paster.restorePending()

        #expect(pasteboard.string(forType: .string) == "copied by user")
    }

    @Test func refusesSecureInputAndLeavesClipboardUntouched() async throws {
        pasteboard.clearContents()
        pasteboard.setString("previous", forType: .string)
        let sender = RecordingKeySender(pasteboard: pasteboard)

        await #expect(throws: InjectionError.secureInputActive(app: "Microsoft Edge")) {
            try await injector(sender, secure: true).inject("secret")
        }
        #expect(sender.seenAtPaste.isEmpty)
        #expect(pasteboard.string(forType: .string) == "previous")
    }

    @Test func restoresNonTextContentExactly() async throws {
        let custom = NSPasteboard.PasteboardType("com.example.custom")
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3])
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setData(png, forType: .png)
        item.setData(Data("custom".utf8), forType: custom)
        pasteboard.writeObjects([item])
        let before = PasteboardSnapshot.capture(pasteboard)

        try await injector(RecordingKeySender(pasteboard: pasteboard)).inject("text")

        #expect(await waitUntil { PasteboardSnapshot.capture(pasteboard) == before })
        #expect(pasteboard.data(forType: .png) == png)
    }

    @Test func restoredClipboardKeepsTheFormatOrder() async throws {
        // Apps pick the first type they understand: rich text must stay ahead of plain text.
        let types: [NSPasteboard.PasteboardType] = [.rtf, .html, .string, .init("com.example.a"), .init("com.example.b")]
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        for type in types { item.setData(Data(type.rawValue.utf8), forType: type) }
        pasteboard.writeObjects([item])
        let before = pasteboard.pasteboardItems?.first?.types

        try await injector(RecordingKeySender(pasteboard: pasteboard)).inject("text")

        #expect(await waitUntil { pasteboard.pasteboardItems?.first?.types == before })
    }

    @Test func emptyClipboardStaysEmptyAfterPaste() async throws {
        pasteboard.clearContents()
        try await injector(RecordingKeySender(pasteboard: pasteboard)).inject("text")
        #expect(await waitUntil { pasteboard.string(forType: .string) == nil })
    }

    @Test func pastesSwedishCharactersExactly() async throws {
        pasteboard.clearContents()
        let sender = RecordingKeySender(pasteboard: pasteboard)
        let text = "Hej! Kan du skicka rapporten – på fredag? Åsa, Ärla & Örjan."
        try await injector(sender).inject(text)
        #expect(sender.seenAtPaste == [text])
    }

    /// A password manager's concealed item put back after a paste has a new change count, so the
    /// manager's own timer skips it: Wiska removes it after a while instead.
    @Test func aConcealedClipboardPutBackIsClearedLater() async throws {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("s3cret", forType: .string)
        item.setData(Data(), forType: PasteboardInjector.concealedType)
        pasteboard.writeObjects([item])
        let paster = PasteboardInjector(pasteboard: pasteboard, keySender: RecordingKeySender(pasteboard: pasteboard),
                                        restoreDelay: .milliseconds(20), concealedClearAfter: .milliseconds(100),
                                        secureInput: { nil })
        try await paster.inject("dictated text")
        #expect(await waitUntil { pasteboard.string(forType: .string) == "s3cret" })
        #expect(await waitUntil { pasteboard.string(forType: .string) == nil })
    }

    @Test func aPlainClipboardPutBackStays() async throws {
        pasteboard.clearContents()
        pasteboard.setString("plain", forType: .string)
        let paster = PasteboardInjector(pasteboard: pasteboard, keySender: RecordingKeySender(pasteboard: pasteboard),
                                        restoreDelay: .milliseconds(20), concealedClearAfter: .milliseconds(50),
                                        secureInput: { nil })
        try await paster.inject("dictated text")
        #expect(await waitUntil { pasteboard.string(forType: .string) == "plain" })
        try await Task.sleep(for: .milliseconds(200))
        #expect(pasteboard.string(forType: .string) == "plain")
    }
}
