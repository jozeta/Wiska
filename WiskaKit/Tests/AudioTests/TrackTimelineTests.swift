import Testing
@testable import Audio

struct TrackTimelineTests {
    @Test func theFirstBufferAtTheStartIsKeptAsItIs() {
        var timeline = TrackTimeline()
        #expect(timeline.place(at: 0, count: 1_600) == .init(silence: 0, skip: 0, keep: 1_600))
        #expect(timeline.written == 1_600)
    }

    /// The side that starts later is padded with silence, so both sides share one clock.
    @Test func aLaterStartIsPaddedWithSilence() {
        var timeline = TrackTimeline()
        #expect(timeline.place(at: 2, count: 1_600) == .init(silence: 32_000, skip: 0, keep: 1_600))
        #expect(timeline.written == 33_600)
    }

    /// A few milliseconds of jitter between buffers is not a gap.
    @Test func jitterIsIgnored() {
        var timeline = TrackTimeline()
        _ = timeline.place(at: 0, count: 1_600)
        #expect(timeline.place(at: 0.105, count: 1_600) == .init(silence: 0, skip: 0, keep: 1_600))
        #expect(timeline.place(at: 0.195, count: 1_600) == .init(silence: 0, skip: 0, keep: 1_600))
        #expect(timeline.written == 4_800)
    }

    /// No buffers for a while (nothing playing): the gap becomes silence of the same length.
    @Test func aGapIsFilledWithSilence() {
        var timeline = TrackTimeline()
        _ = timeline.place(at: 0, count: 1_600)            // 0.0–0.1 s
        #expect(timeline.place(at: 1, count: 1_600) == .init(silence: 14_400, skip: 0, keep: 1_600))
        #expect(timeline.written == 17_600)                // ends at 1.1 s
    }

    /// A buffer that starts well before what's already written overlaps it: the overlap is dropped.
    @Test func anOverlapIsDropped() {
        var timeline = TrackTimeline()
        _ = timeline.place(at: 0, count: 16_000)           // 0–1 s
        #expect(timeline.place(at: 0.5, count: 16_000) == .init(silence: 0, skip: 8_000, keep: 8_000))
        #expect(timeline.written == 24_000)
    }

    /// Before the shared start (the other side's first buffer came in first but is later):
    /// only what lands after the start is kept.
    @Test func audioBeforeTheSharedStartIsDropped() {
        var timeline = TrackTimeline()
        #expect(timeline.place(at: -0.05, count: 1_600) == .init(silence: 0, skip: 800, keep: 800))
        #expect(timeline.place(at: -1, count: 1_600) == .init(silence: 0, skip: 1_600, keep: 0))
        #expect(timeline.written == 800)
    }

    /// A nonsense timestamp can't make the file grow without end.
    @Test func theTimelineNeverRunsPastItsLimit() {
        var timeline = TrackTimeline(maxSeconds: 10)
        let placement = timeline.place(at: 1_000_000, count: 1_600)
        #expect(placement == .init(silence: 160_000, skip: 0, keep: 0))
        #expect(timeline.written == 160_000)
        #expect(timeline.place(at: .nan, count: 1_600).keep == 0)
        #expect(timeline.written == 160_000)
    }

    /// An invalid timestamp: the buffer follows on from the last one.
    @Test func aBufferWithoutATimeFollowsOn() {
        var timeline = TrackTimeline()
        _ = timeline.place(at: 0, count: 1_600)
        #expect(timeline.place(at: .nan, count: 1_600) == .init(silence: 0, skip: 0, keep: 1_600))
        #expect(timeline.written == 3_200)
    }

    /// Two sides with different starts and gaps end up on the same clock.
    @Test func twoSidesLineUp() {
        var you = TrackTimeline()
        var others = TrackTimeline()
        for index in 0..<50 { _ = you.place(at: Double(index) * 0.1, count: 1_600) }        // 0–5 s
        for index in 15..<25 { _ = others.place(at: Double(index) * 0.1, count: 1_600) }    // 1.5–2.5 s
        for index in 40..<50 { _ = others.place(at: Double(index) * 0.1, count: 1_600) }    // 4–5 s
        #expect(you.written == 80_000)
        #expect(others.written == 80_000)
    }
}
