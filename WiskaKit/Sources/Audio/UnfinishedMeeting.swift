import Core
import Foundation
import Observation

/// A stopped meeting recording that hasn't become a transcript yet. It's kept until a transcript
/// was made from it (or the user discards it), so a cancelled or failed transcription can be
/// tried again instead of losing the call. Quitting Wiska removes it (`MeetingFolders.sweep`).
@MainActor @Observable
public final class UnfinishedMeeting {
    private static let log = Log.logger("Audio")

    public private(set) var recording: MeetingRecorder.Recording?

    public init() {}

    /// Holds `recording`; an older one still held is deleted (only one is kept).
    public func keep(_ recording: MeetingRecorder.Recording) {
        if let older = self.recording, older.folder != recording.folder { remove(older) }
        self.recording = recording
    }

    /// Runs `work` on the held recording. When it returns, the audio has done its job and is
    /// deleted; when it throws (cancelled included), the recording stays for another try.
    /// Nil when nothing is held.
    public func transcribe<T>(_ work: (MeetingRecorder.Recording) async throws -> T) async throws -> T? {
        guard let recording else { return nil }
        let result = try await work(recording)
        // Cancelled meanwhile (the window closed): a result that came back anyway has nobody to
        // go to, so the recording stays for another try.
        try Task.checkCancellation()
        if self.recording?.folder == recording.folder { self.recording = nil }
        remove(recording)
        return result
    }

    /// Throws the held recording away.
    public func discard() {
        guard let recording else { return }
        self.recording = nil
        remove(recording)
    }

    private func remove(_ recording: MeetingRecorder.Recording) {
        do {
            try FileManager.default.removeItem(at: recording.folder)
        } catch {
            Self.log.error("meeting: recording not deleted: \(Log.summary(error), privacy: .public)")
        }
    }
}
