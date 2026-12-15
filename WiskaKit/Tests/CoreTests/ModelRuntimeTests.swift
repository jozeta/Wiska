import Foundation
import Testing
@testable import Core

actor Concurrency {
    private(set) var running = 0
    private(set) var most = 0
    private(set) var runs = 0
    func enter() { running += 1; runs += 1; most = max(most, running) }
    func leave() { running -= 1 }
}

/// whisper.cpp may not run twice at once on one model: calls wait for each other.
struct ModelRuntimeTests {
    let directory = URL(fileURLWithPath: "/tmp/model")

    @Test func callsRunOneAtATime() async throws {
        let runtime = ModelRuntime<Int> { _ in 1 }
        let tracker = Concurrency()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<4 {
                group.addTask {
                    try await runtime.use(from: directory) { _ in
                        await tracker.enter()
                        try await Task.sleep(for: .milliseconds(50))
                        await tracker.leave()
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(await tracker.most == 1)
        #expect(await tracker.runs == 4)
    }

    /// A request that timed out while the model was loading never runs afterwards.
    @Test func cancelledRequestDoesNotRun() async throws {
        let runtime = ModelRuntime<Int> { _ in
            try? await Task.sleep(for: .milliseconds(200))
            return 1
        }
        let tracker = Concurrency()
        let request = Task {
            try await runtime.use(from: directory) { _ in await tracker.enter(); await tracker.leave() }
        }
        try await Task.sleep(for: .milliseconds(50))
        request.cancel()
        _ = await request.result
        try await Task.sleep(for: .milliseconds(300))
        #expect(await tracker.runs == 0)
    }

    /// Settings → Models → "Free memory after": a new limit applies to the model in memory now.
    @Test func aShorterIdleLimitLetsTheModelGo() async throws {
        let runtime = ModelRuntime<Int>(idleLimit: .seconds(60)) { _ in 1 }
        _ = try await runtime.load(from: directory)
        await runtime.setIdleLimit(.milliseconds(50))
        try await Task.sleep(for: .milliseconds(300))
        #expect(await runtime.isLoaded == false)
    }

    /// A call that starts just before the idle limit runs out keeps its model: it isn't let go
    /// (nor its memory freed) mid-use, and the next call doesn't load it again.
    @Test func idleLimitNeverUnloadsAModelInUse() async throws {
        let loads = Concurrency()
        let releases = Concurrency()
        let runtime = ModelRuntime<Int>(idleLimit: .milliseconds(300), release: {
            Task { await releases.enter() }
        }) { _ in
            await loads.enter()
            return 1
        }
        _ = try await runtime.load(from: directory)
        try await Task.sleep(for: .milliseconds(250))
        let loadedThroughout = try await runtime.use(from: directory) { _ in
            try await Task.sleep(for: .milliseconds(200))
            return await runtime.isLoaded
        }
        try await Task.sleep(for: .milliseconds(50))
        #expect(loadedThroughout)
        #expect(await releases.runs == 0)
        _ = try await runtime.use(from: directory) { _ in 0 }
        #expect(await loads.runs == 1)
    }

    /// A call waiting for its turn also keeps the model.
    @Test func idleLimitNeverUnloadsWhileACallWaits() async throws {
        let loads = Concurrency()
        let runtime = ModelRuntime<Int>(idleLimit: .milliseconds(150)) { _ in
            await loads.enter()
            return 1
        }
        let unloadedMidUse = Concurrency()
        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    try await runtime.use(from: directory) { _ in
                        try await Task.sleep(for: .milliseconds(200))
                        if await !runtime.isLoaded { await unloadedMidUse.enter() }
                    }
                }
            }
            try await group.waitForAll()
        }
        #expect(await unloadedMidUse.runs == 0)
        #expect(await loads.runs == 1)
        try await Task.sleep(for: .milliseconds(400))
        #expect(await runtime.isLoaded == false)   // let go once everyone is done
    }

    /// "Never": the model stays until Wiska quits.
    @Test func noIdleLimitKeepsTheModel() async throws {
        let runtime = ModelRuntime<Int>(idleLimit: .milliseconds(50)) { _ in 1 }
        await runtime.setIdleLimit(nil)
        _ = try await runtime.load(from: directory)
        try await Task.sleep(for: .milliseconds(300))
        #expect(await runtime.isLoaded)
    }
}

/// Cancel at the moment a download starts: no crash ("task created in an invalidated session").
struct ProgressDownloadCancelTests {
    @Test func cancelledBeforeStartingThrowsInsteadOfCrashing() async {
        let destination = FileManager.default.temporaryDirectory.appendingPathComponent("never-\(UUID()).bin")
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try await ProgressDownload.download(from: URL(string: "https://example.invalid/file")!, to: destination,
                                                progress: { _ in })
        }
        await #expect(throws: (any Error).self) { try await task.value }
    }
}
