import Testing
@testable import Audio

@MainActor
final class FakeVolume: OutputVolume {
    var device: String? = "headphones"
    var values: [String: Float] = [:]
    var settable = true
    /// Bluetooth applies a change a moment later: reads still give the old volume until `apply()`.
    var applyLater = false
    private var pending: [String: Float] = [:]
    private(set) var sets: [(String, Float)] = []
    init(_ value: Float?) { if let value { values["headphones"] = value } }
    var value: Float? {
        get { values["headphones"] }
        set { values["headphones"] = newValue }
    }
    func defaultDevice() -> String? { device }
    func volume(of device: String) -> Float? { values[device] }
    func setVolume(_ volume: Float, of device: String) -> Bool {
        guard settable, values[device] != nil else { return false }
        sets.append((device, volume))
        if applyLater { pending[device] = volume } else { values[device] = volume }
        return true
    }
    func apply() {
        for (device, volume) in pending { values[device] = volume }
        pending = [:]
    }
}

@MainActor
final class MemoryStore {
    var saved: [VolumeDucker.Ducked] = []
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
        output.values["speakers"] = 0.5
        let ducker = ducker(output)
        ducker.duck()
        output.device = "speakers"
        ducker.restore()
        #expect(output.values["headphones"] == 0.6)
        #expect(output.values["speakers"] == 0.5)
    }

    /// Bluetooth: applied late and rounded to the device's own steps (0.15 asked, 0.125 set).
    @Test func aLateRoundedChangeIsStillRestored() {
        let output = FakeVolume(0.5)
        output.applyLater = true
        let ducker = ducker(output)
        ducker.duck()
        output.applyLater = false
        output.value = 0.125
        ducker.restore()
        #expect(output.value == 0.5)
    }

    /// Turned off by the user while lowered: silence is their choice.
    @Test func turnedAllTheWayDownStaysDown() {
        let output = FakeVolume(0.4)
        let ducker = ducker(output)
        ducker.duck()
        output.value = 0
        ducker.restore()
        #expect(output.value == 0)
    }

    /// Already about one volume step: 30% of it would round to silence on a stepped device, and
    /// nothing could tell that from the user's own choice. It's quiet enough: left alone.
    @Test func aVeryLowVolumeIsLeftAlone() {
        let output = FakeVolume(0.0625)
        let ducker = ducker(output)
        ducker.duck()
        #expect(output.sets.isEmpty)
    }

    /// A volume key press is a 1/16 step: that's the user, and it stays.
    @Test func aVolumeKeyStepIsTheUsers() {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck()
        output.value = 0.24 + 0.0625 * 2
        ducker.restore()
        #expect(abs((output.value ?? 0) - 0.365) < 0.001)
    }

    /// A quick fn tap (or fn as a modifier) is over before the delay: the sound never dips.
    @Test func aShortPressNeverLowersTheSound() async throws {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck(after: .milliseconds(80))
        ducker.restore()
        try await Task.sleep(for: .milliseconds(160))
        #expect(output.sets.isEmpty)
        #expect(output.value == 0.8)
    }

    @Test func aHeldDictationIsLoweredAfterTheDelay() async throws {
        let output = FakeVolume(0.8)
        let ducker = ducker(output)
        ducker.duck(after: .milliseconds(20))
        for _ in 0..<100 where output.sets.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        #expect(abs((output.value ?? 0) - 0.24) < 0.001)
        ducker.restore()
        #expect(output.value == 0.8)
    }

    /// The volume change lands after setVolume returns: restore still recognises Wiska's level.
    @Test func aChangeAppliedLaterIsStillRestored() {
        let output = FakeVolume(0.5)
        output.applyLater = true
        let ducker = ducker(output)
        ducker.duck()
        output.apply()
        output.applyLater = false
        ducker.restore()
        #expect(output.value == 0.5)
    }

    /// Bluetooth headphones drop out while listening: they get their volume back once they return.
    @Test func aDeviceThatLeftIsRestoredWhenItReturns() {
        let output = FakeVolume(0.6)
        output.values["speakers"] = 0.5
        let store = MemoryStore()
        let ducker = ducker(output, store: store)
        ducker.duck()
        let lowered = output.value
        output.values["headphones"] = nil
        output.device = "speakers"
        ducker.restore()
        #expect(!store.saved.isEmpty)   // still owed
        output.values["headphones"] = lowered
        output.device = "headphones"
        ducker.duck()                 // the next dictation
        ducker.restore()
        #expect(output.value == 0.6)
        #expect(store.saved.isEmpty)
    }

    /// Plugged back in (Core Audio says the devices changed): restored at once, no dictation needed.
    @Test func settleRestoresADeviceThatCameBack() {
        let output = FakeVolume(0.8)
        output.values["speakers"] = 0.5
        let ducker = ducker(output)
        ducker.duck()
        let lowered = output.value
        output.values["headphones"] = nil
        output.device = "speakers"
        ducker.restore()
        output.values["headphones"] = lowered
        ducker.settle()
        #expect(output.value == 0.8)
    }

    /// Wiska quit or crashed while the sound was down: the next launch puts it back.
    @Test func aLeftoverDuckIsRestoredAtLaunch() {
        let output = FakeVolume(0.8)
        let store = MemoryStore()
        ducker(output, store: store).duck()
        #expect(!store.saved.isEmpty)
        ducker(output, store: store).restoreLeftover()
        #expect(output.value == 0.8)
        #expect(store.saved.isEmpty)
    }

    @Test func restoringClearsTheSavedState() {
        let output = FakeVolume(0.8)
        let store = MemoryStore()
        let ducker = ducker(output, store: store)
        ducker.duck()
        ducker.restore()
        #expect(store.saved.isEmpty)
    }
}
