import AppKit
import Audio
import Cleanup
import Core
import Dictation
import Injection
import Parakeet
import SwiftUI
import UniformTypeIdentifiers

enum TranscribeFileWindow {
    static let id = "transcribe-file"
    static let title = "Transcribe"

    static func open(_ openWindow: OpenWindowAction) {
        NSApp.activate()
        openWindow(id: id)
        DispatchQueue.main.async {
            NSApp.windows.first { $0.title == title }?.orderFrontRegardless()
        }
    }
}

/// A recording (voice memo, meeting, interview) to text, with the speech engine dictation uses.
/// Everything runs on this Mac; nothing is kept in History.
struct TranscribeFileView: View {
    let model: AppModel

    private enum Phase: Equatable {
        case idle
        case recording
        case loading
        case transcribing(Double)
        case cleaningUp(Double)
        case identifyingSpeakers
        case writingNotes(Double)
        case done
        case failed(String)
    }

    @State private var phase = Phase.idle
    @State private var file: URL?
    @State private var language = LanguageChoice.automatic
    @State private var text = ""
    @State private var summary = ""
    @State private var task: Task<Void, Never>?
    @State private var dropTargeted = false
    @State private var permissionMissing = false
    @AppStorage("transcribeFileCleanUp") private var cleanUp = true
    @AppStorage("meetingIdentifySpeakers") private var identifySpeakers = true
    @AppStorage("meetingWriteNotes") private var writeNotes = true
    /// How many people are on the call besides you; 0 lets Wiska work it out.
    @AppStorage("meetingPeople") private var people = 0
    /// The last meeting, kept so names given below rewrite its transcript and notes.
    @State private var meeting: AppModel.MeetingResult?
    @State private var names: [Speaker: String] = [:]

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 12) {
            Picker("Transcribe", selection: $model.transcribeMode) {
                Text("Audio File").tag(AppModel.TranscribeMode.file)
                Text("Meeting").tag(AppModel.TranscribeMode.meeting)
            }
            .pickerStyle(.segmented).labelsHidden().fixedSize()
            .disabled(isBusy || phase == .recording)
            HStack {
                if model.transcribeMode == .file {
                    Button("Choose File…", action: choose)
                        .disabled(isBusy)
                    Text(file?.lastPathComponent ?? "or drop an audio file here")
                        .foregroundStyle(file == nil ? .secondary : .primary)
                        .lineLimit(1).truncationMode(.middle)
                } else {
                    meetingControls
                }
                Spacer()
                Toggle("Clean up", isOn: $cleanUp)
                    .help("Remove fillers and fix punctuation, as for a dictation (words like “new line” stay words)")
                    .disabled(isBusy)
                Picker("Language", selection: $language) {
                    Text("Auto-detect").tag(LanguageChoice.automatic)
                    ForEach(model.settings.enabledLanguages, id: \.self) { language in
                        Text("\(language.flag) \(language.displayName)").tag(LanguageChoice.fixed(language))
                    }
                }
                .fixedSize()
                .disabled(isBusy)
            }
            if model.transcribeMode == .meeting && phase != .recording && !isBusy {
                meetingOptions
            }
            status
            if model.transcribeMode == .meeting && model.unfinishedMeeting.recording != nil && !isBusy && phase != .recording {
                unfinishedMeetingRow
            } else if model.transcribeMode == .file && model.unfinishedMeeting.recording != nil && !isBusy {
                Label("A meeting recording is waiting to be transcribed: see the Meeting tab.", systemImage: "waveform")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.transcribeMode == .meeting, let meeting, !MeetingTranscription.samples(meeting.segments).isEmpty {
                speakerNames(meeting)
            }
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    if text.isEmpty && !isBusy && phase != .recording {
                        Text(model.transcribeMode == .file
                             ? "The text appears here. Audio up to three hours: m4a, mp3, wav, aiff, caf…"
                             : "Records a call or meeting: your microphone is “You”, the Mac’s sound (Zoom, Teams, FaceTime…) is “Others”. Use headphones for a clean split. Tell the others you’re recording.")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding()
                    }
                }
                .overlay(RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.accentColor, lineWidth: dropTargeted ? 2 : 0))
            HStack {
                Text("Uses your speech engine settings; runs on this Mac and isn't saved in History.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Copy") {
                    AXSelectionReader.clipboardWillBeWrittenByWiska(.general)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                }
                .disabled(text.isEmpty)
                Button("Save…", action: save)
                    .disabled(text.isEmpty)
            }
        }
        .padding(16)
        .frame(minWidth: 560, minHeight: 380)
        .dropDestination(for: URL.self) { urls, _ in
            guard !isBusy, phase != .recording, let url = urls.first else { return false }
            model.transcribeMode = .file
            start(url)
            return true
        } isTargeted: { dropTargeted = $0 }
        .onAppear {
            // Closed while recording: the meeting carried on (or the system stopped it), so pick it up again.
            // An unfinished recording doesn't switch tabs: "Transcribe Audio File…" opens on Audio File,
            // which mentions it (the Meeting tab offers Transcribe Again / Discard).
            if model.meetingRecorder.isRecording || model.meetingRecorder.interruption != nil {
                model.transcribeMode = .meeting
                phase = .recording
            }
        }
        .onDisappear {
            // A recording in progress carries on (the menu shows "Recording Meeting…"); only
            // transcribing stops with its window, and a meeting's recording is kept for Transcribe Again.
            task?.cancel()
        }
    }

    @ViewBuilder private var status: some View {
        switch phase {
        case .idle, .recording:
            if phase == .recording, let interruption = model.meetingRecorder.interruption {
                Label("Recording stopped: \(interruption) What was recorded until then is kept: transcribe it or discard it.",
                      systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            } else if permissionMissing {
                HStack {
                    Label("Wiska needs Screen & System Audio Recording to hear the call.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                    Button("Open System Settings") {
                        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
                    }
                }
            }
        case .loading:
            HStack { ProgressView().controlSize(.small); Text("Reading the file…") }
        case .transcribing(let fraction):
            progressRow("Transcribing", fraction)
        case .cleaningUp(let fraction):
            progressRow("Cleaning up", fraction)
        case .identifyingSpeakers:
            HStack { ProgressView().controlSize(.small); Text("Telling the voices apart…") }
        case .writingNotes(let fraction):
            progressRow("Writing notes", fraction)
        case .done:
            Text(summary).font(.caption).foregroundStyle(.secondary)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
        }
    }

    private func progressRow(_ title: String, _ fraction: Double) -> some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            ProgressView(value: fraction)
            Text("\(Int(fraction * 100))%").monospacedDigit().frame(width: 40, alignment: .trailing)
            Button("Stop") { task?.cancel() }
        }
    }

    private var isBusy: Bool {
        switch phase {
        case .loading, .transcribing, .cleaningUp, .identifyingSpeakers, .writingNotes: true
        default: false
        }
    }

    /// What happens after a meeting: tell the people apart, write notes.
    private var meetingOptions: some View {
        let store = model.speakerModel
        return HStack(spacing: 14) {
            Toggle("Identify speakers", isOn: $identifySpeakers)
                .help("Tells the people on the call apart by voice: Speaker 1, Speaker 2… You name them afterwards.")
            if identifySpeakers {
                // Downloaded in Settings → Models; here only a warning while it's missing.
                if !store.isInstalled {
                    Label("Speaker model not downloaded — Settings → Models", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.orange)
                        .help("Without it the call is one speaker, “Others”.")
                }
                Picker("People on the call", selection: $people) {
                    Text("Auto").tag(0)
                    ForEach(1...8, id: \.self) { Text("\($0)").tag($0) }
                }
                .fixedSize()
                .help("Not counting you. Telling Wiska how many there are helps the most when voices sound alike.")
            }
            Toggle("Write notes", isOn: $writeNotes)
                .help("A summary, decisions and action items, written on this Mac by your language model")
                .disabled(model.notesGenerator == nil)
            if model.notesGenerator == nil {
                Text("Notes need Apple Intelligence or Gemma").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    /// Name the people on the call; the transcript and notes follow.
    private func speakerNames(_ meeting: AppModel.MeetingResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Who's who? Name the speakers and the transcript and notes follow.")
                .font(.caption).foregroundStyle(.secondary)
            ForEach(MeetingTranscription.samples(meeting.segments), id: \.speaker) { sample in
                HStack {
                    Text(sample.speaker.displayName).frame(width: 80, alignment: .leading)
                    TextField("Name", text: Binding(get: { names[sample.speaker] ?? "" },
                                                    set: { names[sample.speaker] = $0; renderMeeting() }))
                        .frame(width: 150)
                    Text("“\(sample.line)”").font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
                }
            }
        }
        .padding(8)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 8))
    }

    /// The meeting as text: notes (if any), then the transcript, with the names given so far.
    private func renderMeeting() {
        guard let meeting else { return }
        let transcript = MeetingTranscription.transcript(meeting.segments, names: names)
        text = meeting.notes.map { "Notes\n\n\(MeetingTranscription.rename($0, names: names))\n\nTranscript\n\n\(transcript)" }
            ?? transcript
    }

    /// A meeting that was stopped, closed or failed before its transcript: try again or let it go.
    private var unfinishedMeetingRow: some View {
        HStack {
            Label("The last recording wasn't transcribed. It stays on this Mac until you transcribe or discard it, or quit Wiska.",
                  systemImage: "waveform")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Transcribe Again", action: stopMeeting)
            Button("Discard") {
                model.unfinishedMeeting.discard()
                if case .failed = phase { phase = .idle }
            }
        }
    }

    /// Start / stop, the time so far, and a meter for each side.
    @ViewBuilder private var meetingControls: some View {
        if phase == .recording {
            let stopped = model.meetingRecorder.interruption != nil
            Button(stopped ? "Transcribe Recording" : "Stop & Transcribe", action: stopMeeting)
                .keyboardShortcut(.defaultAction)
            Button("Discard") {
                phase = .idle
                Task { await model.discardMeeting() }
            }
            if !stopped {
                meetingMeters
            }
        } else {
            Button("Start Recording", action: startMeeting)
                .disabled(isBusy || model.unfinishedMeeting.recording != nil)
                .help(model.unfinishedMeeting.recording != nil ? "Transcribe or discard the last recording first." : "")
        }
    }

    private var meetingMeters: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { timeline in
            let started = model.meetingRecorder.startedAt ?? timeline.date
            let levels = model.meetingRecorder.levels
            HStack(spacing: 10) {
                Image(systemName: "record.circle").foregroundStyle(.red)
                Text(Duration.seconds(timeline.date.timeIntervalSince(started))
                    .formatted(.time(pattern: .hourMinuteSecond)))
                    .monospacedDigit()
                meter("You", levels.you)
                meter("Others", levels.others)
            }
        }
    }

    private func meter(_ label: String, _ level: Float) -> some View {
        HStack(spacing: 4) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Capsule().fill(.quaternary).frame(width: 50, height: 5)
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.accentColor).frame(width: 50 * CGFloat(level), height: 5)
                }
        }
    }

    private func startMeeting() {
        permissionMissing = false
        text = ""
        meeting = nil
        names = [:]
        Task {
            do {
                try await model.meetingRecorder.start()
                ScreenRecordingPermission.confirm()   // macOS's capture question is behind us
                phase = .recording
            } catch MeetingRecorder.RecorderError.notAllowed {
                permissionMissing = true   // the recorder has logged it
                phase = .idle
            } catch {
                phase = .failed("Couldn't start recording (\(error.localizedDescription)). Check that a microphone is connected, then try again.")
            }
        }
    }

    private func stopMeeting() {
        phase = .loading
        let language = language
        let cleanUp = cleanUp
        task = Task {
            let started = ContinuousClock.now
            do {
                meeting = try await model.finishMeeting(language: language, cleanUp: cleanUp,
                                                        identifySpeakers: identifySpeakers, people: people == 0 ? nil : people,
                                                        writeNotes: writeNotes) { step, fraction in
                    switch step {
                    case .transcribing: phase = .transcribing(fraction)
                    case .cleaningUp: phase = .cleaningUp(fraction)
                    case .identifyingSpeakers: phase = .identifyingSpeakers
                    case .writingNotes: phase = .writingNotes(fraction)
                    }
                }
                renderMeeting()
                let seconds = Int((ContinuousClock.now - started).seconds.rounded())
                summary = text.isEmpty ? "No speech found." : "\(Log.words(text).formatted()) words in \(seconds) s"
                phase = .done
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(TranscribeFileView.message(for: error))
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio, .movie]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        start(url)
    }

    private func start(_ url: URL) {
        file = url
        text = ""
        phase = .loading
        let language = language
        let cleanUp = cleanUp
        task = Task {
            let started = ContinuousClock.now
            do {
                let result = try await model.transcribeFile(url, language: language, cleanUp: cleanUp) { step, fraction in
                    phase = step == .transcribing ? .transcribing(fraction) : .cleaningUp(fraction)
                }
                text = result.text
                let seconds = Int((ContinuousClock.now - started).seconds.rounded())
                let heard = result.language.map { " · \($0.flag) \($0.displayName)" } ?? ""
                summary = result.text.isEmpty ? "No speech found."
                    : "\(Log.words(result.text).formatted()) words in \(seconds) s\(heard)"
                phase = .done
            } catch is CancellationError {
                phase = .idle
            } catch {
                phase = .failed(TranscribeFileView.message(for: error))
            }
        }
    }

    private func save() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = model.transcribeMode == .meeting
            ? "Meeting \(Date().formatted(.iso8601.year().month().day())).txt"
            : (file?.deletingPathExtension().lastPathComponent ?? "Transcript") + ".txt"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
        } catch {
            phase = .failed("Couldn't save: \(error.localizedDescription)")
        }
    }

    static func message(for error: Error) -> String {
        switch error {
        case AudioFileLoader.LoadError.tooLong: "The recording is longer than three hours."
        case let error as NSError where error.domain == NSOSStatusErrorDomain || error.domain == "com.apple.coreaudio.avfaudio":
            "That file isn't audio Wiska can read."
        default: "Couldn't transcribe: \(error.localizedDescription)"
        }
    }
}
