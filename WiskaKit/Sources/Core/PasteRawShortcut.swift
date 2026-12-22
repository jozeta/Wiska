/// The global shortcut that swaps the last pasted dictation for the words as spoken
/// ("Replace with what I said"). Raw values are stored in settings.
public enum PasteRawShortcut: String, Sendable, CaseIterable, Codable {
    case off
    case controlOptionR
    case optionCommandR
    case controlOptionCommandR

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .controlOptionR: "⌃⌥R"
        case .optionCommandR: "⌥⌘R"
        case .controlOptionCommandR: "⌃⌥⌘R"
        }
    }

    /// The key: R (Carbon's kVK_ANSI_R).
    public var keyCode: UInt32? { self == .off ? nil : 15 }

    /// Carbon modifier flags (cmdKey 256, optionKey 2048, controlKey 4096).
    public var carbonModifiers: UInt32 {
        switch self {
        case .off: 0
        case .controlOptionR: 4096 | 2048
        case .optionCommandR: 2048 | 256
        case .controlOptionCommandR: 4096 | 2048 | 256
        }
    }
}
