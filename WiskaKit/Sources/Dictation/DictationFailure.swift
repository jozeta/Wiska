public enum DictationFailure: Equatable, Sendable {
    case noSpeech
    /// The microphone sent only silence: muted, or the wrong input device.
    case micSilent
    /// The text would have gone into a password field in `app`; `copied`: it's on the clipboard.
    case secureInput(app: String?, copied: Bool)
    case audio(String)
    case transcription(String)
    case injection(String)
    case editUnavailable
    case selectionTooLong
    case editFailed
    case editRefused
    case writeFailed

    /// Short text for the HUD.
    public var message: String {
        switch self {
        case .noSpeech: "No speech detected"
        case .micSilent: "Mic heard nothing — check the input in System Settings → Sound"
        case .secureInput(let app, true): app.map { "Password field in \($0) — copied, press ⌘V" }
            ?? "Password field — copied, press ⌘V"
        case .secureInput(let app, false): app.map { "Can't type into a password field in \($0)" }
            ?? "Can't type into a password field"
        case .audio: "Microphone unavailable"
        case .transcription: "Couldn't transcribe"
        case .injection: "Couldn't insert text"
        case .editUnavailable: "Command mode needs a language model"
        case .selectionTooLong: "Selection too long"
        case .editFailed: "Couldn't edit — try again"
        case .editRefused: "Apple Intelligence won't edit this text"
        case .writeFailed: "Couldn't write — try again"
        }
    }
}
