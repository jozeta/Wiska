import Core
import FluidAudio
import Foundation
import Synchronization
import Testing
@testable import Parakeet

struct DownloadFailed: Error {}

final class FakeDownloader: ModelDownloader, @unchecked Sendable {
    var installed: Bool
    var fail = false
    var delay: Duration = .zero
    var progressSteps: [Double] = [0.5]
    init(installed: Bool) { self.installed = installed }

    func download(to directory: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("partial".utf8).write(to: directory.appendingPathComponent("part.bin"))
        progressSteps.forEach(progress)
        if delay > .zero { try await Task.sleep(for: delay) }
        if fail { throw DownloadFailed() }
        installed = true
        progress(1)
    }

    func exists(at directory: URL) -> Bool { installed }
}

/// The first download takes a while and doesn't stop when cancelled; later ones are quick.
final class SlowFirstDownloader: ModelDownloader {
    private let calls = Mutex(0)
    func download(to directory: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        if call == 1 { await Task.detached { try? await Task.sleep(for: .milliseconds(300)) }.value }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("model".utf8).write(to: directory.appendingPathComponent("part.bin"))
    }

    func exists(at directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("part.bin").path)
    }
}

@MainActor
struct ParakeetModelStoreTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("pk-\(UUID().uuidString)")

    private func waitWhileDownloading(_ store: ParakeetModelStore) async throws {
        for _ in 0..<200 {
            if case .downloading = store.status { try await Task.sleep(for: .milliseconds(10)) } else { return }
        }
    }

    private func markComplete() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data().write(to: dir.appendingPathComponent(ParakeetModelStore.completionMarker))
    }

    @Test func startsReadyWhenModelExists() throws {
        try markComplete()
        #expect(ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: true)).status == .ready)
    }

    @Test func defaultDirectoryIsWhereFluidAudioActuallyStoresTheModel() {
        // FluidAudio writes to <parent>/<Repo.folderName> (repo slug minus "-coreml"), not to the
        // directory passed in. Pin to FluidAudio's own name so the folder we mark/delete is the
        // folder it writes — a hardcoded guess broke this once.
        #expect(ParakeetModelStore.defaultDirectory.lastPathComponent == Repo.parakeetV3.folderName)
        #expect(Repo.parakeetV3.folderName == "parakeet-tdt-0.6b-v3")
    }

    /// Remove, then Download again: when the first attempt ends, it leaves the new download alone.
    @Test func aRemovedDownloadEndingLateLeavesTheNewOneAlone() async throws {
        let store = ParakeetModelStore(directory: dir, downloader: SlowFirstDownloader())
        store.download()
        try await Task.sleep(for: .milliseconds(50))
        store.remove()
        store.download()
        try await waitWhileDownloading(store)
        try await Task.sleep(for: .milliseconds(500))   // the first attempt has ended
        #expect(store.status == .ready)
        #expect(FileManager.default.fileExists(atPath: dir.appendingPathComponent(ParakeetModelStore.completionMarker).path))
    }

    /// Removed while downloading and nothing new started: what the old attempt wrote late goes.
    @Test func aRemovedDownloadEndingLateLeavesNoFiles() async throws {
        let store = ParakeetModelStore(directory: dir, downloader: SlowFirstDownloader())
        store.download()
        try await Task.sleep(for: .milliseconds(50))
        store.remove()
        try await Task.sleep(for: .milliseconds(500))   // the first attempt has ended
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func storeLocksFluidAudioOffline() {
        // Review C2: loading must never fall back to downloading.
        ModelHub.offlineMode = false
        _ = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: false))
        #expect(ModelHub.offlineMode == true)
    }

    @Test func filesWithoutCompletionMarkerAreTreatedAsPartialAndDeleted() throws {
        // Review I1: app quit mid-download can leave files that FluidAudio considers present.
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: true))
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func successfulDownloadWritesCompletionMarker() async throws {
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: false))
        store.download()
        try await waitWhileDownloading(store)
        #expect(FileManager.default.fileExists(
            atPath: dir.appendingPathComponent(ParakeetModelStore.completionMarker).path))
    }

    @Test func partialFilesAreNotInstalled() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("junk".utf8).write(to: dir.appendingPathComponent("x.bin"))
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: false))
        #expect(store.status == .notDownloaded)
        #expect(!store.isInstalled)
    }

    @Test func successfulDownloadBecomesReady() async throws {
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: false))
        store.download()
        try await waitWhileDownloading(store)
        #expect(store.status == .ready)
        #expect(store.isInstalled)
    }

    @Test func failedDownloadCleansUpAndReportsFailure() async throws {
        let downloader = FakeDownloader(installed: false)
        downloader.fail = true
        let store = ParakeetModelStore(directory: dir, downloader: downloader)
        store.download()
        try await waitWhileDownloading(store)
        guard case .failed = store.status else {
            Issue.record("expected failed, got \(store.status)")
            return
        }
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func cancelledDownloadReturnsToNotDownloaded() async throws {
        let downloader = FakeDownloader(installed: false)
        downloader.delay = .seconds(5)
        let store = ParakeetModelStore(directory: dir, downloader: downloader)
        store.download()
        try await Task.sleep(for: .milliseconds(50))
        store.cancelDownload()
        try await waitWhileDownloading(store)
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    @Test func progressNeverGoesBackwards() async throws {
        let downloader = FakeDownloader(installed: false)
        downloader.progressSteps = [0.6, 0.3]
        downloader.delay = .seconds(5)   // stays downloading while we look; cancelled below
        let store = ParakeetModelStore(directory: dir, downloader: downloader)
        store.download()
        // Wait for the progress hops (timing varies under load), then give the 0.3 hop time to land.
        for _ in 0..<200 where store.status == .downloading(0) { try await Task.sleep(for: .milliseconds(10)) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(store.status == .downloading(0.6))
        store.cancelDownload()
        try await waitWhileDownloading(store)
    }

    @Test func removeDeletesTheModel() throws {
        try markComplete()
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: true))
        store.remove()
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: dir.path))
    }

    /// Whoever loads the model hears about a finished download even when Settings is closed.
    @Test func finishedDownloadIsAnnounced() async throws {
        let store = ParakeetModelStore(directory: dir, downloader: FakeDownloader(installed: false))
        var announced = 0
        store.onDownloaded = { announced += 1 }
        store.download()
        try await waitWhileDownloading(store)
        #expect(store.status == .ready)
        #expect(announced == 1)
    }
}
