/// Keeps one side of a meeting on the shared clock. Buffers arrive with their own presentation
/// times, and a side can start later than the other or pause (nothing playing): each buffer is
/// placed where its time says, after silence for any gap, without what overlaps audio already
/// written. Both sides then line up frame for frame, which `MeetingTranscription` relies on.
/// Pure: the recorder does the writing.
public struct TrackTimeline: Sendable, Equatable {
    /// What to write for one buffer: `silence` frames first, then `keep` of its frames after
    /// skipping the first `skip`.
    public struct Placement: Sendable, Equatable {
        public let silence: Int
        public let skip: Int
        public let keep: Int

        public init(silence: Int, skip: Int, keep: Int) {
            self.silence = silence
            self.skip = skip
            self.keep = keep
        }
    }

    public let sampleRate: Double
    /// Differences up to this many frames are timing jitter (and the converter's delay), not gaps.
    public let tolerance: Int
    /// The timeline never runs past this, whatever a timestamp says.
    public let maxFrames: Int
    /// Frames written so far, silence included: where the next buffer follows on.
    public private(set) var written = 0

    /// Defaults: 16 kHz, 20 ms of jitter, three hours (the longest recording Wiska reads).
    public init(sampleRate: Double = 16_000, tolerance seconds: Double = 0.02, maxSeconds: Double = 3 * 3_600) {
        self.sampleRate = sampleRate
        self.tolerance = Int(seconds * sampleRate)
        self.maxFrames = Int(maxSeconds * sampleRate)
    }

    /// A buffer of `count` frames that starts `offset` seconds after the shared start (negative:
    /// before it; not finite: no usable time, so it follows on).
    public mutating func place(at offset: Double, count: Int) -> Placement {
        let count = max(count, 0)
        let expected = offset.isFinite ? Int(max(min(offset * sampleRate, Double(maxFrames)), -Double(maxFrames)).rounded()) : written
        var silence = 0
        var skip = 0
        if expected - written > tolerance {
            silence = min(expected, maxFrames) - written
        } else if written - expected > tolerance {
            skip = min(written - expected, count)
        }
        let keep = max(0, min(count - skip, maxFrames - written - silence))
        written += silence + keep
        return Placement(silence: silence, skip: skip, keep: keep)
    }
}
