import Testing
@testable import Audio

@MainActor
final class FakeVolume: OutputVolume {
    var device: UInt32? = 1
    var values: [UInt32: Float] = [:]
    var settable = true
    private(set) var sets: [(UInt32, Float)] = []
    init(_ value: Float?) { if let value { values[1] = value } }
    var value: Float? {
        get { values[1] }
        set { values[1] = newValue }
    }
    func defaultDevice() -> UInt32? { device }
    func volume(of device: UInt32) -> Float? { values[device] }
    func setVolume(_ volume: Float, of device: UInt32) -> Bool {
        guard settable, values[device] != nil else { return false }
        sets.append((device, volume))
        values[device] = volume
        return true
    }
}

@MainActor
final class MemoryStore {
    var saved: VolumeDucker.Ducked?
}

/// "Lower other sound while dictating": down while listening, back after, never fighting the user.
@MainActor
struct VolumeDuckerTests {
    func ducker(_ output: FakeVolume, store: MemoryStore = MemoryStore()) -> VolumeDucker {
        VolumeDucker(output: output, load: { store.saved }, save: { store.saved = $0 })
    }

    @Test func lowersToThirtyPercentAndRestores() {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck()
        #expect(abs(output.value! - 0.24) < 0.001)
        ducker.restore()
        #expect(output.value == 0.8)
    }

    @Test func duckingTwiceKeepsTheFirstVolume() {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck()
        ducker.duck()
        ducker.restore()
        #expect(output.value == 0.8)
    }

    @Test func aVolumeTheUserChangedMeanwhileStays() {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck()
        output.value = 0.5
        ducker.restore()
        #expect(output.value == 0.5)
    }

    @Test func restoreWithoutDuckDoesNothing() {
        let output = FakeVolume(0.8)
        ducker(output).restore()
        #expect(output.sets.isEmpty)
    }

    @Test func restoreTwiceRestoresOnce() {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck()
        ducker.restore()
        output.value = 0.24   // the user turned it down later to the same level
        ducker.restore()
        #expect(output.value == 0.24)
    }

    @Test func aDeviceWithoutVolumeIsLeftAlone() {
        let output = FakeVolume(nil)
        let ducker = ducker(output)
        ducker.duck()
        ducker.restore()
        #expect(output.sets.isEmpty)
    }

    @Test func aRefusedChangeIsNotRestored() {
        let output = FakeVolume(0.8)
        output.settable = false
        let ducker = ducker(output)
        ducker.duck()
        output.settable = true
        ducker.restore()
        #expect(output.sets.isEmpty)
    }

    @Test func silenceStaysSilent() {
        let output = FakeVolume(0)
        let ducker = ducker(output)
        ducker.duck()
        ducker.restore()
        #expect(output.sets.isEmpty)
    }

    /// Headphones unplugged mid-dictation: the headphones get their volume back, not the speakers.
    @Test func theLoweredDeviceIsRestoredAfterTheOutputChanges() {
        let output = FakeVolume(0.6)
        output.values[2] = 0.5
        let ducker = ducker(output)
        ducker.duck()
        output.device = 2
        ducker.restore()
        #expect(output.values[1] == 0.6)
        #expect(output.values[2] == 0.5)
    }

    /// Wiska quit or crashed while the sound was down: the next launch puts it back.
    @Test func aLeftoverDuckIsRestoredAtLaunch() {
        let output = FakeVolume(0.8)
        let store = MemoryStore()
        ducker(output, store: store).duck()
        #expect(store.saved != nil)
        ducker(output, store: store).restoreLeftover()
        #expect(output.value == 0.8)
        #expect(store.saved == nil)
    }

    @Test func restoringClearsTheSavedState() {
        let output = FakeVolume(0.8)
        let store = MemoryStore()
        let ducker = ducker(output, store: store)
        ducker.duck()
        ducker.restore()
        #expect(store.saved == nil)
    }
}
