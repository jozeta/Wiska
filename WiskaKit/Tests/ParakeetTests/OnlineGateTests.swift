import Foundation
import Synchronization
import Testing
@testable import Parakeet

/// Records what the gate sets FluidAudio's process-wide "allow network" flag to.
final class FlagRecorder: Sendable {
    private let state = Mutex<[Bool]>([])
    var values: [Bool] { state.withLock { $0 } }
    var current: Bool? { values.last }
    func set(_ online: Bool) { state.withLock { $0.append(online) } }
}

/// The speaker model (21 MB) and Parakeet (~600 MB) can download at once: the first to finish
/// must not turn the network off under the other.
struct OnlineGateTests {
    @Test func staysOnlineUntilTheLastDownloadEnds() async throws {
        let flag = FlagRecorder()
        let gate = OnlineGate { flag.set($0) }
        let long = Task {
            try await gate.withOnline { try await Task.sleep(for: .milliseconds(300)) }
        }
        try await Task.sleep(for: .milliseconds(50))
        try await gate.withOnline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(flag.current == true)   // the short one ended; the long one still needs the network
        try await long.value
        #expect(flag.current == false)
        #expect(flag.values == [true, false])
    }

    @Test func goesOfflineWhenADownloadFails() async {
        let flag = FlagRecorder()
        let gate = OnlineGate { flag.set($0) }
        await #expect(throws: CancellationError.self) {
            try await gate.withOnline { throw CancellationError() }
        }
        #expect(flag.values == [true, false])
    }

    /// A store created mid-download locks FluidAudio offline only once nothing is downloading.
    @Test func lockingOfflineWaitsForRunningDownloads() async throws {
        let flag = FlagRecorder()
        let gate = OnlineGate { flag.set($0) }
        gate.lockOffline()
        #expect(flag.current == false)
        let running = Task { try await gate.withOnline { try await Task.sleep(for: .milliseconds(150)) } }
        try await Task.sleep(for: .milliseconds(50))
        gate.lockOffline()
        #expect(flag.current == true)
        try await running.value
        #expect(flag.current == false)
    }
}
