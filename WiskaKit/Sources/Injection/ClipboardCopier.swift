import AppKit
import Core

/// Puts the text on the clipboard and leaves it there (Settings → "Copy to clipboard only").
@MainActor
public final class ClipboardCopier: TextInjector {
    private let pasteboard: NSPasteboard
    private let concealed: Bool
    private let clearAfter: Duration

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
        let earlier = PasteboardSnapshot.capture(pasteboard)
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: PasteboardInjector.concealedType)
        item.setData(Data(), forType: PasteboardInjector.transientType)
        pasteboard.clearContents()
        pasteboard.writeObjects([item])
        let ours = pasteboard.changeCount
        Task { [pasteboard, clearAfter] in
            try? await Task.sleep(for: clearAfter)
            guard pasteboard.changeCount == ours else { return }
            AXSelectionReader.clipboardWillBeWrittenByWiska(pasteboard)
            earlier.restore(to: pasteboard)
        }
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
