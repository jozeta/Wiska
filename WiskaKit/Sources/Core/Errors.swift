public enum AudioError: Error, Equatable {
    case noInputDevice
    case unsupportedFormat
    case engineFailed(String)
}

public enum TranscriptionError: Error, Equatable {
    case unsupportedLocale(String)
    case noCompatibleAudioFormat
}

public enum InjectionError: Error, Equatable {
    /// The text would go into a password field (`app`: whose, when known).
    case secureInputActive(app: String?)
    case eventCreationFailed
}

/// Typing is blocked because the text would go into a password field.
public struct SecureInputBlock: Equatable, Sendable {
    /// The app showing the password field, when known.
    public let app: String?
    /// Known to be a password: a password field, a terminal, or the holding app in front. Not
    /// when only secure input is on and the field couldn't be read (refused anyway, to be safe).
    public let certain: Bool

    public init(app: String?, certain: Bool = true) {
        self.app = app
        self.certain = certain
    }
}
