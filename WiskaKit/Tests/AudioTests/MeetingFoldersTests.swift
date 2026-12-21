import Foundation
import ScreenCaptureKit
import Testing
@testable import Audio

struct MeetingFoldersTests {
    private func scratch() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("meeting-folders-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aNewFolderIsNamedForTheSweep() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = try MeetingFolders.make(in: directory)
        #expect(folder.lastPathComponent.hasPrefix(MeetingFolders.prefix))
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: folder.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    /// Left behind by a crash or a quit mid-meeting: removed, with their audio. Nothing else is touched.
    @Test func theSweepRemovesOnlyMeetingFolders() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = try MeetingFolders.make(in: directory)
        let second = try MeetingFolders.make(in: directory)
        try Data([1, 2, 3]).write(to: first.appendingPathComponent("you.caf"))
        try Data([1, 2, 3]).write(to: second.appendingPathComponent("others.caf"))
        let other = directory.appendingPathComponent("something-else")
        try FileManager.default.createDirectory(at: other, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(MeetingFolders.prefix + "note.txt")
        try Data([1]).write(to: file)

        #expect(MeetingFolders.sweep(in: directory, isRunning: { _ in false }) == 2)

        #expect(!FileManager.default.fileExists(atPath: first.path))
        #expect(!FileManager.default.fileExists(atPath: second.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    private func folder(_ name: String, in directory: URL) throws -> URL {
        let url = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func aNewFolderNamesItsOwner() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let folder = try MeetingFolders.make(in: directory, pid: 4242)
        #expect(folder.lastPathComponent.hasPrefix(MeetingFolders.prefix + "4242-"))
        #expect(MeetingFolders.owner(of: folder.lastPathComponent) == 4242)
        #expect(MeetingFolders.owner(of: MeetingFolders.prefix + UUID().uuidString) == nil)
    }

    /// The Debug build and the /Applications copy share $TMPDIR: launching one must not delete the
    /// other's live recording. A dead owner's folders, and legacy ones without an owner, go.
    @Test func theLaunchSweepKeepsALiveInstancesFolders() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let live = try MeetingFolders.make(in: directory, pid: 100)
        let dead = try MeetingFolders.make(in: directory, pid: 200)
        let legacy = try folder(MeetingFolders.prefix + UUID().uuidString, in: directory)

        #expect(MeetingFolders.sweep(in: directory, isRunning: { $0 == 100 }) == 2)

        #expect(FileManager.default.fileExists(atPath: live.path))
        #expect(!FileManager.default.fileExists(atPath: dead.path))
        #expect(!FileManager.default.fileExists(atPath: legacy.path))
    }

    /// At quit our own folders go, though our process is still running; another live instance's stay.
    @Test func theQuitSweepRemovesOurOwnFolders() throws {
        let directory = try scratch()
        defer { try? FileManager.default.removeItem(at: directory) }
        let ours = try MeetingFolders.make(in: directory, pid: 100)
        let other = try MeetingFolders.make(in: directory, pid: 300)

        #expect(MeetingFolders.sweep(in: directory, removingOwner: 100, isRunning: { _ in true }) == 1)

        #expect(!FileManager.default.fileExists(atPath: ours.path))
        #expect(FileManager.default.fileExists(atPath: other.path))
    }

    /// After a reboot Wiska may get its crashed run's id again: at launch a folder named for our
    /// own id is a leftover, not ours (we haven't recorded anything yet).
    @Test func theLaunchSweepRemovesAFolderWithOurOwnId() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try MeetingFolders.make(in: directory, pid: getpid())
        #expect(MeetingFolders.sweep(in: directory, isRunning: { _ in true }) == 1)
    }

    /// A crashed Wiska's id may be reused by another program: only a running process with our
    /// name keeps its folders.
    @Test func isRunningKnowsThisProcess() {
        #expect(MeetingFolders.isRunning(getpid()))
        #expect(!MeetingFolders.isRunning(99_999_999))
        #expect(!MeetingFolders.isRunning(1))   // launchd: running, but not Wiska
    }

    @Test func sweepingAMissingDirectoryDoesNothing() {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID())")
        #expect(MeetingFolders.sweep(in: missing) == 0)
    }
}

struct RecorderErrorTests {
    /// Declining the capture question (or a revoked permission) is the permission hint's case.
    @Test func aDeclinedCaptureIsAPermissionProblem() {
        let declined = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue)
        #expect(MeetingRecorder.classify(declined) as? MeetingRecorder.RecorderError == .notAllowed)
        #expect(MeetingRecorder.classify(MeetingRecorder.RecorderError.notAllowed) as? MeetingRecorder.RecorderError == .notAllowed)
    }

    /// Anything else (no microphone, a capture failure) is not: it's reported as it is.
    @Test func otherFailuresAreNotPermissionProblems() {
        let other = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.failedToStart.rawValue)
        #expect(MeetingRecorder.classify(other) as? MeetingRecorder.RecorderError == nil)
        #expect((MeetingRecorder.classify(other) as NSError).code == other.code)
        let io = CocoaError(.fileWriteOutOfSpace)
        #expect(MeetingRecorder.classify(io) as? MeetingRecorder.RecorderError == nil)
    }
}
