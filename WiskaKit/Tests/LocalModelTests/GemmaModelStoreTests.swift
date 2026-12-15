import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import LocalModel

struct FakeRepoDownloader: RepoDownloader {
    var fails = false
    func download(to directory: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: directory.appendingPathComponent("config.json"))
        progress(0.5)
        if fails { throw URLError(.networkConnectionLost) }
        progress(1)
    }
}

/// The first download takes a while and doesn't stop when cancelled; later ones are quick.
final class SlowFirstRepoDownloader: RepoDownloader {
    private let calls = Mutex(0)
    func download(to directory: URL, progress: @escaping @Sendable (Double) -> Void) async throws {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        if call == 1 { await Task.detached { try? await Task.sleep(for: .milliseconds(300)) }.value }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: directory.appendingPathComponent("config.json"))
    }
}

@MainActor
struct GemmaModelStoreTests {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("gemma-\(UUID().uuidString)")

    func waitWhileDownloading(_ store: GemmaModelStore) async {
        while case .downloading = store.status { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func downloadsMarksCompleteAndReportsReady() async {
        let store = GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(), freeSpace: { 10_000_000_000 })
        let done = Box(false)
        store.onDownloaded = { done.value = true }
        #expect(store.status == .notDownloaded)
        store.download()
        await waitWhileDownloading(store)
        #expect(store.status == .ready)
        #expect(done.value)
        #expect(GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(), freeSpace: { nil }).isInstalled)
    }

    @Test func failedDownloadIsRemoved() async {
        let store = GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(fails: true), freeSpace: { nil })
        store.download()
        await waitWhileDownloading(store)
        #expect(store.status == .failed("Download failed — try again"))
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test func notEnoughDiskSpaceSaysSoFirst() {
        let store = GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(), freeSpace: { 2_000_000_000 })
        store.download()
        #expect(store.status == .failed("Needs about 6 GB free"))
    }

    /// A download interrupted by quitting leaves files without the marker: removed at launch.
    @Test func partialDownloadIsRemovedAtLaunch() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("x".utf8).write(to: directory.appendingPathComponent("model.safetensors"))
        let store = GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(), freeSpace: { nil })
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    /// Remove, then Download again: when the first attempt ends, it leaves the new download alone.
    @Test func aRemovedDownloadEndingLateLeavesTheNewOneAlone() async throws {
        let store = GemmaModelStore(directory: directory, downloader: SlowFirstRepoDownloader(), freeSpace: { nil })
        store.download()
        try await Task.sleep(for: .milliseconds(50))
        store.remove()
        store.download()
        await waitWhileDownloading(store)
        try await Task.sleep(for: .milliseconds(500))   // the first attempt has ended
        #expect(store.status == .ready)
        #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("config.json").path))
    }

    @Test func removeDeletesTheModel() async {
        let store = GemmaModelStore(directory: directory, downloader: FakeRepoDownloader(), freeSpace: { nil })
        store.download()
        await waitWhileDownloading(store)
        store.remove()
        #expect(store.status == .notDownloaded)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }
}

/// `WISKA_DOWNLOAD_GEMMA=1 swift test --filter GemmaRealDownload`: fetches the real model into the
/// app's folder (5.2 GB), so the app and the real-model tests find it.
@MainActor
struct GemmaRealDownload {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISKA_DOWNLOAD_GEMMA"] == "1"), .timeLimit(.minutes(60)))
    func downloadsGemma() async {
        let store = GemmaModelStore()
        store.download()
        while case .downloading = store.status { try? await Task.sleep(for: .seconds(1)) }
        #expect(store.status == .ready)
    }
}

@MainActor final class Box<Value> { var value: Value; init(_ value: Value) { self.value = value } }

/// File names come from the Hugging Face API: none may land outside the model folder.
struct DownloadPathTests {
    let directory = URL(fileURLWithPath: "/tmp/models/gemma")

    @Test func ordinaryNamesStayInside() throws {
        #expect(try HuggingFaceRepoDownloader.destination(for: "model.safetensors", in: directory).path
                == "/tmp/models/gemma/model.safetensors")
        #expect(try HuggingFaceRepoDownloader.destination(for: "sub/tokenizer.json", in: directory).path
                == "/tmp/models/gemma/sub/tokenizer.json")
    }

    @Test(arguments: ["../../Library/LaunchAgents/x.plist", "/etc/passwd", "a/../../b", "..", ""])
    func escapingNamesAreRefused(name: String) {
        #expect(throws: (any Error).self) { try HuggingFaceRepoDownloader.destination(for: name, in: directory) }
    }
}

/// Each downloaded file is checked against what Hugging Face lists for it: its size, and for
/// large (LFS) files its SHA-256. A file that doesn't match is deleted and the download fails.
struct DownloadCheckTests {
    typealias File = HuggingFaceRepoDownloader.Listing.File
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("hf-\(UUID().uuidString)")
    let contents = Data("weights".utf8)
    var sha: String { KBSHA.hex(contents) }

    func write() throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("model.safetensors")
        try contents.write(to: url)
        return url
    }

    @Test func theListingsSizesAndChecksumsAreRead() throws {
        let json = #"""
        {"sha":"abc","siblings":[{"rfilename":"config.json","size":12},
         {"rfilename":"model.safetensors","size":7,"lfs":{"sha256":"ff00","size":7}}]}
        """#
        let listing = try JSONDecoder().decode(HuggingFaceRepoDownloader.Listing.self, from: Data(json.utf8))
        #expect(listing.siblings[0].size == 12)
        #expect(listing.siblings[0].lfs == nil)
        #expect(listing.siblings[1].lfs?.sha256 == "ff00")
    }

    @Test func aMatchingFilePasses() async throws {
        let url = try write()
        try await HuggingFaceRepoDownloader.verify(File(rfilename: "model.safetensors", size: 7,
                                                        lfs: .init(sha256: sha, size: 7)), at: url)
        try await HuggingFaceRepoDownloader.verify(File(rfilename: "config.json", size: 7, lfs: nil), at: url)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aWrongChecksumIsDeleted() async throws {
        let url = try write()
        await #expect(throws: (any Error).self) {
            try await HuggingFaceRepoDownloader.verify(
                File(rfilename: "model.safetensors", size: 7, lfs: .init(sha256: String(repeating: "0", count: 64), size: 7)),
                at: url)
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func aWrongSizeIsDeleted() async throws {
        let url = try write()
        await #expect(throws: (any Error).self) {
            try await HuggingFaceRepoDownloader.verify(File(rfilename: "config.json", size: 8, lfs: nil), at: url)
        }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

enum KBSHA {
    static func hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
