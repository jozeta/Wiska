import AppIntents
import Core
import Foundation

/// Shortcuts, Siri and Spotlight actions. They run on this Mac like the menu does; nothing
/// leaves it.
struct ToggleDictationIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Dictation"
    /// Your dictations and microphone: never from a locked Mac (Siri can run while locked).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Starts a hands-free dictation, or finishes the one that's listening.")
    /// Time for Spotlight, Siri or Shortcuts to hand focus back to the app underneath.
    static let focusDelay: Duration = .milliseconds(500)
    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        // Spotlight, Siri or the Shortcuts app is in front as this runs: give focus back to the
        // app the text is for, so the dictation starts (and pastes) there.
        try? await Task.sleep(for: Self.focusDelay)
        model.toggleDictation()
        return .result()
    }
}

struct PasteLastDictationIntent: AppIntent {
    static let title: LocalizedStringResource = "Paste Last Dictation"
    /// Your dictations and microphone: never from a locked Mac (Siri can run while locked).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Pastes your last dictation at the cursor again.")
    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some IntentResult {
        model.pasteLastDictation(after: ToggleDictationIntent.focusDelay)   // not into Spotlight
        return .result()
    }
}

struct GetLastDictationIntent: AppIntent {
    static let title: LocalizedStringResource = "Get Last Dictation"
    /// Your dictations and microphone: never from a locked Mac (Siri can run while locked).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Gives your last dictation's text to the shortcut, without pasting it.")
    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some ReturnsValue<String> {
        .result(value: model.lastDictation ?? "")
    }
}

struct TranscribeAudioFileIntent: AppIntent {
    static let title: LocalizedStringResource = "Transcribe Audio File"
    /// Your dictations and microphone: never from a locked Mac (Siri can run while locked).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication
    static let description = IntentDescription("Transcribes an audio or video file on this Mac and cleans up the text.")
    @Parameter(title: "File", supportedContentTypes: [.audio, .movie])
    var file: IntentFile
    @Dependency private var model: AppModel

    @MainActor
    func perform() async throws -> some ReturnsValue<String> {
        // A file Shortcuts hands over as data gets a temporary copy, removed when done.
        var temporary: URL?
        let url: URL
        if let fileURL = file.fileURL {
            url = fileURL
        } else {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            url = folder.appendingPathComponent(SafeFileName.make(file.filename))
            try file.data.write(to: url)
            temporary = folder
        }
        defer { if let temporary { try? FileManager.default.removeItem(at: temporary) } }
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let result = try await model.transcribeFile(url, language: .automatic, cleanUp: true) { _, _ in }
        return .result(value: result.text)
    }
}

struct WiskaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ToggleDictationIntent(), phrases: ["Toggle dictation in \(.applicationName)",
                                                              "Dictate with \(.applicationName)"],
                    shortTitle: "Toggle Dictation", systemImageName: "mic")
        AppShortcut(intent: PasteLastDictationIntent(), phrases: ["Paste last dictation in \(.applicationName)"],
                    shortTitle: "Paste Last Dictation", systemImageName: "doc.on.clipboard")
        AppShortcut(intent: GetLastDictationIntent(), phrases: ["Get last dictation from \(.applicationName)"],
                    shortTitle: "Get Last Dictation", systemImageName: "text.quote")
    }
}
