import AVFoundation
import Core
import Testing
@testable import Audio

struct AudioFileLoaderTests {
    /// Any rate and channel count comes back as 16 kHz mono.
    @Test func a44kStereoFileBecomes16kMono() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID()).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 88_200)!
        buffer.frameLength = 88_200
        for channel in 0..<2 {
            for index in 0..<88_200 { buffer.floatChannelData![channel][index] = Float(sin(Double(index) * 0.03) * 0.5) }
        }
        try file.write(from: buffer)

        let samples = try AudioFileLoader.samples(from: url)
        #expect(abs(samples.count - 32_000) < 200, "\(samples.count)")   // 2 seconds
        #expect(samples.map(abs).max()! > 0.3)
    }

    @Test func aFileThatIsNotAudioThrows() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("notes-\(UUID()).txt")
        defer { try? FileManager.default.removeItem(at: url) }
        try "hello".write(to: url, atomically: true, encoding: .utf8)
        #expect(throws: (any Error).self) { try AudioFileLoader.samples(from: url) }
    }

    /// A stereo file with the voice only on the second channel isn't read as silence.
    @Test func aStereoFileWithSoundOnlyOnTheRightIsNotSilent() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("right-\(UUID()).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000)!
        buffer.frameLength = 48_000
        for index in 0..<48_000 {
            buffer.floatChannelData![0][index] = 0
            buffer.floatChannelData![1][index] = Float(sin(Double(index) * 0.05) * 0.5)
        }
        try file.write(from: buffer)

        let samples = try AudioFileLoader.samples(from: url)
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
        #expect(rms > 0.1, "\(rms)")
    }

    /// A side of a meeting that never made a sound (no call audio at all) is an empty file: no samples, no error.
    @Test func anEmptyFileHasNoSamples() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("empty-\(UUID()).caf")
        defer { try? FileManager.default.removeItem(at: url) }
        do {
            _ = try AVAudioFile(forWriting: url, settings: AVAudioFormat.speech16kMono.settings,
                                commonFormat: .pcmFormatFloat32, interleaved: false)
        }
        #expect(try AudioFileLoader.samples(from: url).isEmpty)
    }
}
