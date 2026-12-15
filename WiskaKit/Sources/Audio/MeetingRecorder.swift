import AVFoundation
import Core
import Observation
import ScreenCaptureKit

/// Records a meeting: the Mac's own audio (the call: everyone else) and the microphone (you), as
/// two 16 kHz mono files on one clock in a temporary folder (`MeetingFolders`), through
/// ScreenCaptureKit. Needs the "Screen & System Audio Recording" permission; Wiska's own sounds
/// are left out.
@MainActor @Observable
public final class MeetingRecorder {
    private static let log = Log.logger("Audio")

    public enum RecorderError: Error, Equatable {
        /// The permission is missing (or the system refused to share any display).
        case notAllowed
    }

    /// The finished recording: each side's file, for `AudioFileLoader`.
    public struct Recording: Sendable {
        public let others: URL
        public let you: URL
        public let folder: URL
    }

    private var stream: SCStream?
    @ObservationIgnored private var sink: Sink?
    @ObservationIgnored private var observer: StreamObserver?
    public private(set) var startedAt: Date?
    /// A start in progress: a second click meanwhile must not open a second capture.
    @ObservationIgnored private var starting = false
    /// What was recorded before the system stopped the capture; `stop()` hands it over.
    @ObservationIgnored private var interrupted: Recording?
    /// Why the system stopped the recording (a display unplugged, the permission revoked…), in
    /// the system's words; nil while recording normally. What was recorded until then is kept.
    public private(set) var interruption: String?

    public init() {}

    /// Observable, so the menu's "Recording Meeting…" and the Transcribe window follow it.
    public var isRecording: Bool { stream != nil }

    /// The latest loudness of each side (0…1), for meters.
    public var levels: (you: Float, others: Float) { sink?.levels ?? (0, 0) }

    /// `RecorderError.notAllowed` when the permission is missing or was declined; any other
    /// error as it was. Failures are logged (their type only).
    public func start() async throws {
        guard stream == nil, !starting else { return }
        starting = true
        defer { starting = false }
        do {
            try await begin()
        } catch {
            let error = Self.classify(error)
            Self.log.error("meeting: recording not started: \(Log.summary(error), privacy: .public)")
            throw error
        }
    }

    /// The permission problem behind a failed start, if that's what it was: the capture question
    /// declined counts too.
    nonisolated public static func classify(_ error: any Error) -> any Error {
        if error is RecorderError { return error }
        let bridged = error as NSError
        if bridged.domain == SCStreamErrorDomain && bridged.code == SCStreamError.Code.userDeclined.rawValue {
            return RecorderError.notAllowed
        }
        return error
    }

    private func begin() async throws {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        } catch {
            Self.log.error("meeting: no screen capture permission: \(Log.summary(error), privacy: .public)")
            throw RecorderError.notAllowed
        }
        // The main display: the one least likely to be unplugged mid-call.
        let main = CGMainDisplayID()
        guard let display = content.displays.first(where: { $0.displayID == main }) ?? content.displays.first else {
            throw RecorderError.notAllowed
        }
        let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
        let configuration = SCStreamConfiguration()
        configuration.capturesAudio = true
        configuration.captureMicrophone = true
        configuration.excludesCurrentProcessAudio = true
        configuration.sampleRate = 48_000
        configuration.channelCount = 1
        // Video can't be switched off: keep it tiny and rare.
        configuration.width = 2
        configuration.height = 2
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)

        discardInterrupted()
        let folder = try MeetingFolders.make()
        var sink: Sink?
        do {
            let newSink = try Sink(folder: folder)
            sink = newSink
            let observer = StreamObserver { [weak self] stream, error in
                Task { @MainActor in self?.streamStopped(stream, error: error) }
            }
            let stream = SCStream(filter: filter, configuration: configuration, delegate: observer)
            try stream.addStreamOutput(newSink, type: .audio, sampleHandlerQueue: newSink.queue)
            try stream.addStreamOutput(newSink, type: .microphone, sampleHandlerQueue: newSink.queue)
            try await stream.startCapture()
            self.stream = stream
            self.sink = newSink
            self.observer = observer
        } catch {
            // Nothing was recorded: leave nothing behind.
            _ = sink?.close()
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        startedAt = Date()
        interruption = nil
        Self.log.notice("meeting: recording started")
    }

    /// Stops and returns the two files (also after the system stopped the recording: what was
    /// recorded until then).
    public func stop() async throws -> Recording? {
        guard let stream, let sink else {
            defer { interrupted = nil; interruption = nil }
            return interrupted
        }
        self.stream = nil
        self.sink = nil
        observer = nil
        startedAt = nil
        try? await stream.stopCapture()
        let recording = sink.close()
        Self.log.notice("meeting: recording stopped")
        return recording
    }

    /// At quit: stops capturing without waiting and deletes what was recorded. Best effort; the
    /// sweep at the next launch removes anything left (`MeetingFolders.sweep`).
    public func abandon() {
        if let stream { stream.stopCapture { _ in } }
        var folders: [URL] = []
        if let sink { folders.append(sink.close().folder) }
        if let interrupted { folders.append(interrupted.folder) }
        stream = nil
        sink = nil
        observer = nil
        startedAt = nil
        interrupted = nil
        interruption = nil
        for folder in folders { try? FileManager.default.removeItem(at: folder) }
    }

    /// The system ended the capture (display gone, permission revoked, a capture failure): keep
    /// the files written so far and say why.
    private func streamStopped(_ id: ObjectIdentifier, error: any Error) {
        guard let stream, ObjectIdentifier(stream) == id, let sink else { return }
        self.stream = nil
        self.sink = nil
        observer = nil
        startedAt = nil
        interrupted = sink.close()
        interruption = error.localizedDescription
        Self.log.error("meeting: recording stopped by the system: \(Log.summary(error), privacy: .public)")
    }

    private func discardInterrupted() {
        guard let interrupted else { return }
        self.interrupted = nil
        interruption = nil
        try? FileManager.default.removeItem(at: interrupted.folder)
    }

    /// Hears from ScreenCaptureKit when it stops the stream by itself.
    private final class StreamObserver: NSObject, SCStreamDelegate, @unchecked Sendable {
        private let onStop: @Sendable (ObjectIdentifier, any Error) -> Void

        init(onStop: @escaping @Sendable (ObjectIdentifier, any Error) -> Void) {
            self.onStop = onStop
        }

        func stream(_ stream: SCStream, didStopWithError error: any Error) {
            onStop(ObjectIdentifier(stream), error)
        }
    }

    /// Receives both sides on one serial queue and writes them as 16 kHz mono, each buffer at
    /// its presentation time measured from the first buffer of either side.
    private final class Sink: NSObject, SCStreamOutput, @unchecked Sendable {
        let queue = DispatchQueue(label: "Wiska.meeting")
        private let folder: URL
        private var writers: [SCStreamOutputType: Writer] = [:]
        private let lock = NSLock()
        private var latest: (you: Float, others: Float) = (0, 0)
        /// The shared start: both sides' times count from here.
        private var start: CMTime?

        init(folder: URL) throws {
            self.folder = folder
            super.init()
            writers[.audio] = try Writer(url: folder.appendingPathComponent("others.caf"))
            writers[.microphone] = try Writer(url: folder.appendingPathComponent("you.caf"))
        }

        var levels: (you: Float, others: Float) { lock.withLock { latest } }

        func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
            guard let writer = writers[type], sampleBuffer.isValid,
                  let description = sampleBuffer.formatDescription else { return }
            let time = sampleBuffer.presentationTimeStamp
            var offset = Double.nan
            if time.isValid && time.isNumeric {
                if start == nil { start = time }
                if let start { offset = CMTimeSubtract(time, start).seconds }
            }
            let format = AVAudioFormat(cmAudioFormatDescription: description)
            try? sampleBuffer.withAudioBufferList { list, _ in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list.unsafePointer) else { return }
                let level = writer.write(buffer, at: offset)
                lock.withLock {
                    if type == .microphone { latest.you = level } else { latest.others = level }
                }
            }
        }

        func close() -> Recording {
            queue.sync {
                writers.values.forEach { $0.close() }
                return Recording(others: folder.appendingPathComponent("others.caf"),
                                 you: folder.appendingPathComponent("you.caf"), folder: folder)
            }
        }
    }

    /// One side: converted to 16 kHz mono as it arrives and placed on the shared timeline
    /// (`TrackTimeline`): silence for a late start or a gap, overlaps dropped.
    private final class Writer {
        private var file: AVAudioFile?
        private var converter: PCMConverter?
        private var inputFormat: AVAudioFormat?
        private var timeline = TrackTimeline(sampleRate: AudioChunk.sampleRate)
        /// A second of silence, written as often as a gap needs.
        private lazy var silence: AVAudioPCMBuffer? = {
            let frames = AVAudioFrameCount(AudioChunk.sampleRate)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: .speech16kMono, frameCapacity: frames) else { return nil }
            buffer.frameLength = frames
            if let channel = buffer.floatChannelData?[0] { channel.initialize(repeating: 0, count: Int(frames)) }
            return buffer
        }()

        init(url: URL) throws {
            file = try AVAudioFile(forWriting: url, settings: AVAudioFormat.speech16kMono.settings,
                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        }

        /// Writes the buffer, `offset` seconds after the shared start (NaN: unknown, follows on);
        /// returns its loudness (0…1).
        func write(_ buffer: AVAudioPCMBuffer, at offset: Double) -> Float {
            guard let file else { return 0 }
            if inputFormat != buffer.format {
                inputFormat = buffer.format
                converter = try? PCMConverter(from: buffer.format, to: .speech16kMono)
            }
            guard let converted = try? converter?.convert(buffer), converted.frameLength > 0 else { return 0 }
            let placement = timeline.place(at: offset, count: Int(converted.frameLength))
            writeSilence(placement.silence, to: file)
            if placement.keep > 0, let kept = Self.slice(converted, from: placement.skip, count: placement.keep) {
                try? file.write(from: kept)
            }
            let samples = converted.floatSamples
            let power = samples.reduce(0) { $0 + $1 * $1 } / Float(max(samples.count, 1))
            return min(1, power.squareRoot() * 4)
        }

        private func writeSilence(_ frames: Int, to file: AVAudioFile) {
            guard frames > 0, let silence else { return }
            var left = frames
            while left > 0 {
                let count = min(left, Int(silence.frameCapacity))
                silence.frameLength = AVAudioFrameCount(count)
                try? file.write(from: silence)
                left -= count
            }
        }

        private static func slice(_ buffer: AVAudioPCMBuffer, from start: Int, count: Int) -> AVAudioPCMBuffer? {
            if start == 0 && count == Int(buffer.frameLength) { return buffer }
            guard start + count <= Int(buffer.frameLength), let source = buffer.floatChannelData?[0],
                  let part = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(count)),
                  let target = part.floatChannelData?[0] else { return nil }
            part.frameLength = AVAudioFrameCount(count)
            target.update(from: source + start, count: count)
            return part
        }

        func close() { file = nil }
    }
}
