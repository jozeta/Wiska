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

    public init(app: String?) {
        self.app = app
    }
}
