import Testing
@testable import Audio

@MainActor
final class FakeVolume: OutputVolume {
    var value: Float?
    var settable = true
    private(set) var sets: [Float] = []
    init(_ value: Float?) { self.value = value }
    func volume() -> Float? { value }
    func setVolume(_ volume: Float) -> Bool {
        guard settable else { return false }
        sets.append(volume)
        value = volume
        return true
    }
}

/// "Lower other sound while dictating": down while listening, back after, never fighting the user.
@MainActor
struct VolumeDuckerTests {
    @Test func lowersToThirtyPercentAndRestores() {
        let output = FakeVolume(0.8)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        #expect(abs(output.value! - 0.24) < 0.001)
        ducker.restore()
        #expect(output.value == 0.8)
    }

    @Test func duckingTwiceKeepsTheFirstVolume() {
        let output = FakeVolume(0.8)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        ducker.duck()
        ducker.restore()
        #expect(output.value == 0.8)
    }

    @Test func aVolumeTheUserChangedMeanwhileStays() {
        let output = FakeVolume(0.8)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        output.value = 0.5
        ducker.restore()
        #expect(output.value == 0.5)
    }

    @Test func restoreWithoutDuckDoesNothing() {
        let output = FakeVolume(0.8)
        VolumeDucker(output: output).restore()
        #expect(output.sets.isEmpty)
    }

    @Test func restoreTwiceRestoresOnce() {
        let output = FakeVolume(0.8)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        ducker.restore()
        output.value = 0.24   // the user turned it down later to the same level
        ducker.restore()
        #expect(output.value == 0.24)
    }

    @Test func aDeviceWithoutVolumeIsLeftAlone() {
        let output = FakeVolume(nil)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        ducker.restore()
        #expect(output.sets.isEmpty)
    }

    @Test func aRefusedChangeIsNotRestored() {
        let output = FakeVolume(0.8)
        output.settable = false
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        output.settable = true
        ducker.restore()
        #expect(output.sets.isEmpty)
    }

    @Test func silenceStaysSilent() {
        let output = FakeVolume(0)
        let ducker = VolumeDucker(output: output)
        ducker.duck()
        ducker.restore()
        #expect(output.sets.isEmpty)
    }
}
