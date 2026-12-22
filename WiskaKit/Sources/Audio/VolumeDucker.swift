/// The Mac's output devices' volumes, 0…1, by device UID (stable across reconnects); nil or
/// false when a device is gone or has no volume to set (HDMI, some interfaces).
@MainActor
public protocol OutputVolume: AnyObject {
    func defaultDevice() -> String?
    func volume(of device: String) -> Float?
    func setVolume(_ volume: Float, of device: String) -> Bool
}

/// "Lower other sound while dictating": turns the output down while Wiska listens and puts it
/// back afterwards, unless the user changed it meanwhile. It remembers which device it lowered:
/// headphones unplugged mid-dictation get their volume back, also when they return later or
/// after Wiska quit or crashed (the state is kept in `save`).
@MainActor
public final class VolumeDucker {
    public struct Ducked: Codable, Equatable, Sendable {
        public let device: String
        public let original: Float
        /// What Wiska asked for, and what the device reported straight after (it may apply the
        /// change a moment later, or round it).
        public let requested: Float
        public let readBack: Float
    }

    /// Half a volume-key step (1/16): devices round to their own steps (Bluetooth), while one key
    /// press is the user's change.
    static let tolerance: Float = 1.0 / 32
    /// One press of a volume key.
    static let step: Float = 1.0 / 16

    private let output: any OutputVolume
    private let factor: Float
    private let load: @MainActor () -> [Ducked]
    private let save: @MainActor ([Ducked]) -> Void
    private var current: Ducked?
    /// Lowered devices that were gone when it was time to restore them.
    private var owed: [Ducked] = []
    private var pending: Task<Void, Never>?

    public init(output: any OutputVolume, factor: Float = 0.3,
                load: @escaping @MainActor () -> [Ducked] = { [] },
                save: @escaping @MainActor ([Ducked]) -> Void = { _ in }) {
        self.output = output
        self.factor = factor
        self.load = load
        self.save = save
    }

    /// Lowers the sound once `delay` has passed, unless `restore()` comes first: a quick fn tap,
    /// or fn used with another key, never makes the music dip.
    public func duck(after delay: Duration) {
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.duck()
        }
    }

    public func duck() {
        settleOwed()
        guard current == nil, let device = output.defaultDevice(),
              let original = output.volume(of: device), original > 0 else { return }
        let lowered = original * factor
        // Under one volume step a device may round it to silence: already quiet enough.
        guard lowered >= Self.step, output.setVolume(lowered, of: device) else { return }
        current = Ducked(device: device, original: original, requested: lowered,
                         readBack: output.volume(of: device) ?? lowered)
        persist()
    }

    public func restore() {
        pending?.cancel()
        pending = nil
        guard let state = current else { return }
        current = nil
        if !putBack(state) { owed.append(state) }
        persist()
    }

    /// At launch: ducks the last run didn't undo (it quit or crashed while listening).
    public func restoreLeftover() {
        guard current == nil else { return }
        owed = load()
        settleOwed()
    }

    /// Restores lowered devices that were gone and are back (call when the devices change).
    public func settle() { settleOwed() }

    private func settleOwed() {
        guard !owed.isEmpty else { return }
        owed = owed.filter { !putBack($0) }
        persist()
    }

    /// Restores `state` unless the user changed the volume since. False only when the device is
    /// gone, so it can be tried again when it's back.
    private func putBack(_ state: Ducked) -> Bool {
        guard let now = output.volume(of: state.device) else { return false }
        guard now > 0 else { return true }   // turned all the way down: the user's choice
        if abs(now - state.requested) < Self.tolerance || abs(now - state.readBack) < Self.tolerance {
            _ = output.setVolume(state.original, of: state.device)
        }
        return true
    }

    private func persist() {
        save(owed + (current.map { [$0] } ?? []))
    }
}
