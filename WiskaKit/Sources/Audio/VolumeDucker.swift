/// The Mac's output volume, 0…1; nil or false when the device has none to set (HDMI, some
/// interfaces).
@MainActor
public protocol OutputVolume: AnyObject {
    func volume() -> Float?
    func setVolume(_ volume: Float) -> Bool
}

/// "Lower other sound while dictating": turns the output down while Wiska listens and puts it
/// back afterwards, unless the user changed it meanwhile.
@MainActor
public final class VolumeDucker {
    private let output: any OutputVolume
    private let factor: Float
    /// The volume before ducking, and the one Wiska set.
    private var ducked: (original: Float, set: Float)?

    public init(output: any OutputVolume, factor: Float = 0.3) {
        self.output = output
        self.factor = factor
    }

    public func duck() {
        guard ducked == nil, let original = output.volume(), original > 0 else { return }
        let lowered = original * factor
        guard output.setVolume(lowered) else { return }
        // Read back: devices round to their own steps.
        ducked = (original, output.volume() ?? lowered)
    }

    public func restore() {
        guard let ducked else { return }
        self.ducked = nil
        guard let now = output.volume(), abs(now - ducked.set) < 0.01 else { return }
        _ = output.setVolume(ducked.original)
    }
}
