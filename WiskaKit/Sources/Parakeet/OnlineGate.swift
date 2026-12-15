import FluidAudio
import Synchronization

/// FluidAudio's offline switch is one flag for the whole process, checked before every request.
/// Downloads that overlap (speaker model and Parakeet) share it: the network is allowed from the
/// first one's start to the last one's end, and off otherwise.
final class OnlineGate: Sendable {
    private let downloads = Mutex(0)
    private let setOnline: @Sendable (Bool) -> Void

    init(setOnline: @escaping @Sendable (Bool) -> Void) {
        self.setOnline = setOnline
    }

    func withOnline<T>(_ body: () async throws -> T) async throws -> T {
        downloads.withLock { count in
            count += 1
            if count == 1 { setOnline(true) }
        }
        defer {
            downloads.withLock { count in
                count -= 1
                if count == 0 { setOnline(false) }
            }
        }
        return try await body()
    }

    /// Turns the network off, unless a download is running (its end turns it off).
    func lockOffline() {
        downloads.withLock { count in
            if count == 0 { setOnline(false) }
        }
    }
}

/// The gate for FluidAudio's own flag.
let fluidAudioOnline = OnlineGate { ModelHub.offlineMode = !$0 }
