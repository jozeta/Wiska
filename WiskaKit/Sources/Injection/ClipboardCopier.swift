import AppKit
import Core

/// Puts the text on the clipboard and leaves it there (Settings → "Copy to clipboard only").
@MainActor
public final class ClipboardCopier: TextInjector {
    private let pasteboard: NSPasteboard
    private let concealed: Bool
    private let clearAfter: Duration
    /// The user's clipboard from before the first concealed copy, while its restore is pending:
    /// a second copy within the wait keeps it, so the first secret is never what comes back.
    private var pending: (earlier: PasteboardSnapshot, ours: Int, task: Task<Void, Never>)?

    /// `concealed`: text meant for a password field. It's marked so clipboard managers skip it,
    /// and after `clearAfter` the user's earlier clipboard comes back (unless they copied
    /// something else meanwhile).
    public init(pasteboard: NSPasteboard = .general, concealed: Bool = false, clearAfter: Duration = .seconds(60)) {
        self.pasteboard = pasteboard
        self.concealed = concealed
        self.clearAfter = clearAfter
    }

    public func inject(_ text: String) async throws {
        AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
        guard concealed else {
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
            return
        }
        // Still our secret on the clipboard: keep the user's earlier one; they copied since: theirs is newer.
        let earlier = pending.flatMap { $0.ours == pasteboard.changeCount ? $0.earlier : nil }
            ?? PasteboardSnapshot.capture(pasteboard)
        pending?.task.cancel()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: PasteboardInjector.concealedType)
        item.setData(Data(), forType: PasteboardInjector.transientType)
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        let ours = pasteboard.changeCount
        let task = Task { [weak self, pasteboard, clearAfter] in
            try? await Task.sleep(for: clearAfter)
            guard !Task.isCancelled else { return }
            self?.pending = nil
            guard pasteboard.changeCount == ours else { return }
            AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
            earlier.restore(to: pasteboard)
        }
        pending = (earlier, ours, task)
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
