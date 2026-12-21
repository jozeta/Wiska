/// The Mac's output devices' volumes, 0…1; nil or false when a device has none to set (HDMI,
/// some interfaces).
@MainActor
public protocol OutputVolume: AnyObject {
    func defaultDevice() -> UInt32?
    func volume(of device: UInt32) -> Float?
    func setVolume(_ volume: Float, of device: UInt32) -> Bool
}

/// "Lower other sound while dictating": turns the output down while Wiska listens and puts it
/// back afterwards, unless the user changed it meanwhile. It remembers which device it lowered
/// (headphones may be unplugged mid-dictation) and keeps that in `save`, so a launch after a
/// crash or force quit can put the sound back.
@MainActor
public final class VolumeDucker {
    public struct Ducked: Codable, Equatable, Sendable {
        public let device: UInt32
        public let original: Float
        public let lowered: Float
    }

    private let output: any OutputVolume
    private let factor: Float
    private let load: @MainActor () -> Ducked?
    private let save: @MainActor (Ducked?) -> Void
    private var ducked: Ducked?

    public init(output: any OutputVolume, factor: Float = 0.3,
                load: @escaping @MainActor () -> Ducked? = { nil },
                save: @escaping @MainActor (Ducked?) -> Void = { _ in }) {
        self.output = output
        self.factor = factor
        self.load = load
        self.save = save
    }

    public func duck() {
        guard ducked == nil, let device = output.defaultDevice(),
              let original = output.volume(of: device), original > 0 else { return }
        let lowered = original * factor
        guard output.setVolume(lowered, of: device) else { return }
        // Read back: devices round to their own steps.
        let state = Ducked(device: device, original: original, lowered: output.volume(of: device) ?? lowered)
        ducked = state
        save(state)
    }

    public func restore() {
        guard let state = ducked else { return }
        ducked = nil
        save(nil)
        put(back: state)
    }

    /// At launch: a duck the last run didn't undo (it quit or crashed while listening).
    public func restoreLeftover() {
        guard ducked == nil, let state = load() else { return }
        save(nil)
        put(back: state)
    }

    private func put(back state: Ducked) {
        guard let now = output.volume(of: state.device), abs(now - state.lowered) < 0.01 else { return }
        _ = output.setVolume(state.original, of: state.device)
    }
}
