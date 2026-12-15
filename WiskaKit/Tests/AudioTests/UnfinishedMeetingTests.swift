import Foundation
import Testing
@testable import Audio

@MainActor
struct UnfinishedMeetingTests {
    private struct Failure: Error {}

    private func recording() throws -> MeetingRecorder.Recording {
        let folder = try MeetingFolders.make()
        let you = folder.appendingPathComponent("you.caf")
        let others = folder.appendingPathComponent("others.caf")
        try Data([1]).write(to: you)
        try Data([2]).write(to: others)
        return MeetingRecorder.Recording(others: others, you: you, folder: folder)
    }

    private func exists(_ recording: MeetingRecorder.Recording) -> Bool {
        FileManager.default.fileExists(atPath: recording.folder.path)
    }

    /// Cancelled while transcribing (the window closed), a transcript that still comes back has
    /// nobody to go to: the recording is kept.
    @Test func aCancelledTranscriptionKeepsTheRecordingEvenIfItFinishes() async throws {
        let pending = UnfinishedMeeting()
        let recording = try recording()
        pending.keep(recording)
        let task = Task { @MainActor in
            try await pending.transcribe { _ in
                await Task.detached { try? await Task.sleep(for: .milliseconds(100)) }.value   // ignores the cancel
                return 1
            }
        }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(exists(recording))
        #expect(pending.recording?.folder == recording.folder)
        pending.discard()
    }

    @Test func nothingPendingRunsNothing() async throws {
        let pending = UnfinishedMeeting()
        var ran = false
        let result: Int? = try await pending.transcribe { _ in ran = true; return 1 }
        #expect(result == nil)
        #expect(!ran)
    }

    /// A transcript was made: the audio has done its job and is deleted.
    @Test func aTranscriptDeletesTheRecording() async throws {
        let pending = UnfinishedMeeting()
        let recording = try recording()
        pending.keep(recording)
        let result = try await pending.transcribe { $0.folder }
        #expect(result == recording.folder)
        #expect(pending.recording == nil)
        #expect(!exists(recording))
    }

    /// A failure (missing speech assets, a file that won't read) keeps the call for another try.
    @Test func aFailureKeepsTheRecording() async throws {
        let pending = UnfinishedMeeting()
        let recording = try recording()
        defer { try? FileManager.default.removeItem(at: recording.folder) }
        pending.keep(recording)
        await #expect(throws: Failure.self) { try await pending.transcribe { _ -> Int in throw Failure() } }
        #expect(pending.recording?.folder == recording.folder)
        #expect(exists(recording))
    }

    /// Stop, or closing the window, cancels the transcription; the call is still there.
    @Test func cancellingKeepsTheRecording() async throws {
        let pending = UnfinishedMeeting()
        let recording = try recording()
        defer { try? FileManager.default.removeItem(at: recording.folder) }
        pending.keep(recording)
        await #expect(throws: CancellationError.self) { try await pending.transcribe { _ -> Int in throw CancellationError() } }
        #expect(pending.recording != nil)
        #expect(exists(recording))

        // Transcribe Again: this time it works, and the audio goes.
        _ = try await pending.transcribe { _ in 1 }
        #expect(pending.recording == nil)
        #expect(!exists(recording))
    }

    @Test func discardDeletesTheRecording() throws {
        let pending = UnfinishedMeeting()
        let recording = try recording()
        pending.keep(recording)
        pending.discard()
        #expect(pending.recording == nil)
        #expect(!exists(recording))
    }

    /// Only one is kept: a newer recording replaces (and deletes) an older one.
    @Test func aNewerRecordingReplacesAnOlderOne() throws {
        let pending = UnfinishedMeeting()
        let older = try recording()
        let newer = try recording()
        defer { try? FileManager.default.removeItem(at: newer.folder) }
        pending.keep(older)
        pending.keep(newer)
        #expect(pending.recording?.folder == newer.folder)
        #expect(!exists(older))
        #expect(exists(newer))
    }
}
