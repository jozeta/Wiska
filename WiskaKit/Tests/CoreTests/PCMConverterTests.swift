import AVFoundation
import Testing
@testable import Core

struct PCMConverterTests {
    @Test func speechBufferRoundTripsSamples() throws {
        let samples: [Float] = [0, 0.25, -0.5, 1]
        let buffer = try #require(AVAudioPCMBuffer.speech(samples: samples))
        #expect(buffer.format.sampleRate == 16_000)
        #expect(buffer.format.channelCount == 1)
        #expect(buffer.floatSamples == samples)
    }

    @Test func downsamples48kStereoTo16kMono() throws {
        let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let converter = try PCMConverter(from: input, to: .speech16kMono)
        var total = 0
        for _ in 0..<10 {
            let buffer = try #require(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 4_800))
            buffer.frameLength = 4_800
            for channel in 0..<2 {
                let data = try #require(buffer.floatChannelData?[channel])
                for i in 0..<4_800 { data[i] = sin(Float(i) * 2 * .pi * 440 / 48_000) * 0.5 }
            }
            let out = try converter.convert(buffer)
            #expect(out.format.channelCount == 1)
            total += Int(out.frameLength)
        }
        // 1 s of 48 kHz in → ~16 000 frames out (converter keeps a little in its filter).
        #expect((15_680...16_000).contains(total))
    }

    /// Every channel counts: a voice only on the right (a stereo mic, a call app's output) must not
    /// come out silent.
    @Test func stereoWithSignalOnlyOnTheSecondChannelIsNotSilent() throws {
        let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let converter = try PCMConverter(from: input, to: .speech16kMono)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 48_000))
        buffer.frameLength = 48_000
        let left = try #require(buffer.floatChannelData?[0])
        let right = try #require(buffer.floatChannelData?[1])
        for i in 0..<48_000 {
            left[i] = 0
            right[i] = sin(Float(i) * 2 * .pi * 440 / 48_000) * 0.5
        }
        let samples = try converter.convert(buffer).floatSamples
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
        #expect(rms > 0.1, "\(rms)")
    }

    /// The live microphone keeps its first input: on an interface with one mic, the other inputs'
    /// silence and noise must not be averaged in (that halves the level for two inputs).
    @Test func withoutDownmixTheFirstChannelIsKeptAtFullLevel() throws {
        let input = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let converter = try PCMConverter(from: input, to: .speech16kMono, downmix: false)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: input, frameCapacity: 48_000))
        buffer.frameLength = 48_000
        let left = try #require(buffer.floatChannelData?[0])
        let right = try #require(buffer.floatChannelData?[1])
        for i in 0..<48_000 {
            left[i] = sin(Float(i) * 2 * .pi * 440 / 48_000) * 0.5
            right[i] = 0
        }
        let samples = try converter.convert(buffer).floatSamples
        let rms = (samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))).squareRoot()
        #expect(rms > 0.3, "\(rms)")   // a 0.5 sine's RMS is ~0.354; mixed with silence it would be ~0.18
    }
}
