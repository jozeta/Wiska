import AppKit
import Core

/// Puts the text on the clipboard and leaves it there (Settings → "Copy to clipboard only"), or,
/// `concealed`, for a while only: text a password field refused.
@MainActor
public final class ClipboardCopier: TextInjector {
    private let pasteboard: NSPasteboard
    private let concealed: Bool
    private let clearAfter: Duration
    private let pasteWait: Duration
    /// The user's clipboard from before the first concealed copy, while its restore is pending:
    /// a second copy within the wait keeps it, so the first secret is never what comes back.
    private var pending: (earlier: PasteboardSnapshot, text: String, task: Task<Void, Never>)?

    /// `concealed`: text meant for a password field. It stays on this Mac (no Universal Clipboard),
    /// is marked so clipboard managers skip it, and after `clearAfter` the user's earlier clipboard
    /// comes back (unless they copied something else meanwhile). `pasteWait`: how long to wait, at
    /// that point, for a dictation being pasted to finish putting the clipboard back.
    public init(pasteboard: NSPasteboard = .general, concealed: Bool = false, clearAfter: Duration = .seconds(60),
                pasteWait: Duration = .milliseconds(500)) {
        self.pasteboard = pasteboard
        self.concealed = concealed
        self.clearAfter = clearAfter
        self.pasteWait = pasteWait
    }

    public func inject(_ text: String) async throws {
        AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
        guard concealed else {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return
        }
        // Still our secret on the clipboard: keep the user's earlier one; they copied since: theirs is newer.
        let earlier = pending.flatMap { Self.holds($0.text, pasteboard) ? $0.earlier : nil }
            ?? PasteboardSnapshot.capture(pasteboard)
        pending?.task.cancel()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: PasteboardInjector.concealedType)
        item.setData(Data(), forType: PasteboardInjector.transientType)
        item.setData(Data(), forType: Self.passwordFieldCopyType)
        pasteboard.prepareForNewContents(with: .currentHostOnly)
        pasteboard.writeObjects([item])
        let task = Task { [weak self, pasteboard, clearAfter, pasteWait, text, earlier] in
            try? await Task.sleep(for: clearAfter)
            // A dictation being pasted holds the clipboard briefly and then puts our copy back.
            for _ in 0..<20 where !Task.isCancelled && Self.wiskaPasteInProgress(pasteboard, ours: text) {
                try? await Task.sleep(for: pasteWait)
            }
            guard !Task.isCancelled else { return }
            self?.pending = nil
            Self.restore(earlier, over: text, in: pasteboard)   // also if the copier itself is gone
        }
        pending = (earlier, text, task)
    }

    /// Puts the user's earlier clipboard back now if our concealed copy is still there (at quit,
    /// or when the wait is over).
    public func restoreNow() {
        guard let pending else { return }
        pending.task.cancel()
        self.pending = nil
        Self.restore(pending.earlier, over: pending.text, in: pasteboard)
    }

    private static func restore(_ earlier: PasteboardSnapshot, over text: String, in pasteboard: NSPasteboard) {
        // By content, not change count: a paste meanwhile puts our item back with a new count.
        guard holds(text, pasteboard) else { return }
        AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
        // A concealed earlier clipboard (a password manager's copy) had its own timer, which our
        // copy stopped: putting it back would leave it there for good. Empty the clipboard instead.
        if earlier.isConcealed { pasteboard.clearContents() } else { earlier.restore(to: pasteboard) }
    }

    /// Marks Wiska's own copy of a password field's text, so a leftover one can be found.
    static let passwordFieldCopyType = NSPasteboard.PasteboardType("app.wiska.password-field-copy")

    /// At launch: Wiska quit without its timer running (a crash, a forced quit) while its copy of a
    /// password field's text was on the clipboard. Removes that copy, and nothing else.
    public static func clearLeftover(in pasteboard: NSPasteboard = .general) {
        guard pasteboard.types?.contains(passwordFieldCopyType) == true else { return }
        AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
        pasteboard.clearContents()
    }

    /// The clipboard still holds our concealed copy of `text` (the user hasn't copied anything since).
    private static func holds(_ text: String, _ pasteboard: NSPasteboard) -> Bool {
        pasteboard.types?.contains(PasteboardInjector.concealedType) == true
            && pasteboard.string(forType: .string) == text
    }

    /// Another Wiska item than our copy is on the clipboard: a dictation being pasted, whose
    /// PasteboardInjector will put back what was there.
    private static func wiskaPasteInProgress(_ pasteboard: NSPasteboard, ours text: String) -> Bool {
        pasteboard.types?.contains(PasteboardInjector.transientType) == true && !holds(text, pasteboard)
    }
}

/// Inserts or copies, following the setting at the moment the text is ready.
@MainActor
public final class SwitchingInjector: TextInjector {
    private let mode: @MainActor () -> OutputMode
    private let insert: any TextInjector
    private let copy: any TextInjector

    public init(mode: @escaping @MainActor () -> OutputMode, insert: any TextInjector, copy: any TextInjector) {
        self.mode = mode
        self.insert = insert
        self.copy = copy
    }

    public func inject(_ text: String) async throws {
        switch mode() {
        case .insert: try await insert.inject(text)
        case .clipboard: try await copy.inject(text)
        }
    }
}
