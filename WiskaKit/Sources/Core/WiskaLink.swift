import Foundation

/// What a `wiska://` link asks for. Any web page can open one, so links only paste or open
/// windows: starting the microphone is for Shortcuts (App Intents) and the fn key.
public enum WiskaLink: String, Sendable, Equatable, CaseIterable {
    case pasteLast = "paste-last"
    case pasteWhatISaid = "paste-what-i-said"
    case transcribe
    case whatCanISay = "what-can-i-say"
    case settings

    /// `wiska://<action>` (or `wiska:<action>`), any case, a trailing slash and a query ignored.
    public init?(url: URL) {
        guard url.scheme?.lowercased() == "wiska",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        // wiska://action puts it in the host; wiska:action in the path.
        var action = (components.host ?? "") + components.path
        while action.hasSuffix("/") { action.removeLast() }
        while action.hasPrefix("/") { action.removeFirst() }
        self.init(rawValue: action.lowercased())
    }
}
