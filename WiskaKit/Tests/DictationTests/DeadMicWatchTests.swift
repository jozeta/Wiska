import Testing
@testable import Dictation

/// A muted or wrong microphone sends digital silence: say so instead of "No speech detected".
struct DeadMicWatchTests {
    @Test func twoSecondsOfZerosIsADeadMic() {
        var watch = DeadMicWatch()
        #expect(watch.feed(peak: 0, seconds: 1) == false)
        #expect(watch.feed(peak: 0, seconds: 2) == true)
        #expect(watch.feed(peak: 0, seconds: 3) == false)   // once
        #expect(watch.isSilent)
    }

    @Test func notYetTwoSeconds() {
        var watch = DeadMicWatch()
        #expect(watch.feed(peak: 0, seconds: 1.9) == false)
        #expect(!watch.isSilent)
    }

    @Test func anySoundMeansTheMicWorks() {
        var watch = DeadMicWatch()
        #expect(watch.feed(peak: 0, seconds: 0.5) == false)
        #expect(watch.feed(peak: 0.002, seconds: 1) == false)   // a quiet room
        #expect(watch.feed(peak: 0, seconds: 3) == false)
        #expect(!watch.isSilent)
    }

    @Test func soundAfterTheWarningClearsIt() {
        var watch = DeadMicWatch()
        _ = watch.feed(peak: 0, seconds: 2)
        _ = watch.feed(peak: 0.3, seconds: 2.5)   // unmuted mid-dictation
        #expect(!watch.isSilent)
    }
}
