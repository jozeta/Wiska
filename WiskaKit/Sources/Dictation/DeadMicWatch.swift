/// Notices a microphone that sends digital silence (muted, or the wrong input device): real
/// microphones always pick up some room noise, so two seconds of near-zero samples means the
/// user is talking to nothing. Fed each audio chunk's loudest sample and the audio seconds so far.
struct DeadMicWatch {
    /// ≈ −66 dBFS: far below any real room's noise floor.
    static let threshold: Float = 0.000_5
    static let window: Double = 2

    private var heardSound = false
    private var reported = false
    /// The mic has sent only silence for the window, and nothing since.
    private(set) var isSilent = false

    /// True exactly once: when the first `window` seconds were all silence.
    mutating func feed(peak: Float, seconds: Double) -> Bool {
        if peak >= Self.threshold {
            heardSound = true
            isSilent = false
            return false
        }
        guard !heardSound, !reported, seconds >= Self.window else { return false }
        reported = true
        isSilent = true
        return true
    }
}
