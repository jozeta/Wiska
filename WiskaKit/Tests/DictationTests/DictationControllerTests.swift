import Core
import Foundation
import Testing
@testable import Dictation

@MainActor
struct DictationControllerTests {
    let audio = FakeAudio()
    let transcriber = FakeTranscriber()
    let cleaner = FakeCleaner()
    let injector = FakeInjector()
    let selection = FakeSelection()
    let editor = FakeEditor()
    let commandList = Box<[SavedCommand]>([])

    func makeController(maxDuration: Duration = .seconds(300), releaseTail: Duration = .zero,
                        silence: TimeInterval = 30, showPreview: Bool = true,
                        frontmostApp: (@MainActor () -> String?)? = nil, copier: (any TextInjector)? = nil,
                        passwordFieldCopier: (any TextInjector)? = nil,
                        secureInput: @escaping @MainActor () -> SecureInputBlock? = { nil },
                        provider: (@MainActor (LanguageChoice) -> any Transcriber)? = nil) -> DictationController {
        let transcriber = transcriber
        return DictationController(
            audio: audio, transcriber: provider ?? { _ in transcriber }, cleaner: cleaner, injector: injector,
            contextProvider: { DictationContext(appBundleID: "com.apple.TextEdit") },
            handsFreeSilence: { silence }, showPreview: { showPreview }, selection: selection, editor: editor,
            commands: { [commandList] in commandList.value }, secureInput: secureInput,
            frontmostApp: frontmostApp ?? { "com.apple.TextEdit" }, copier: copier,
            passwordFieldCopier: passwordFieldCopier,
            maxDuration: maxDuration, noticeDuration: .seconds(60), releaseTail: releaseTail
        )
    }

    let en = DictationCommand.start(.fixed(.english))

    @Test func happyPathTranscribesCleansAndInjects() async {
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }

        controller.handle(en)
        #expect(controller.state == .listening)
        audio.emit([0.1, 0.2])
        audio.emit([0.3])
        controller.handle(.finish)
        await controller.currentTask?.value

        #expect(transcriber.session.appended == [[0.1, 0.2], [0.3]])
        #expect(transcriber.languages == [.fixed(.english)])
        #expect(cleaner.contexts == [DictationContext(appBundleID: "com.apple.TextEdit", language: .english)])
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(recorder.states == [.listening, .transcribing, .cleaning, .injecting, .idle])
        #expect(controller.lastLatency != nil)
    }

    @Test func startPassesLanguageChoiceToTranscriber() async {
        let controller = makeController()
        controller.handle(.start(.automatic))
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(transcriber.languages == [.automatic])
        #expect(controller.currentChoice == .automatic)
    }

    @Test func automaticDictationReportsDetectedLanguageAfterIdle() async {
        transcriber.session.language = .swedish
        let controller = makeController()
        let detected = Box<[Language]>([])
        let stateAtCallback = Box<DictationController.State?>(nil)
        controller.onLanguageDetected = { [unowned controller] language in
            detected.value.append(language)
            stateAtCallback.value = controller.state
        }
        controller.handle(.start(.automatic))
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(detected.value == [.swedish])
        #expect(stateAtCallback.value == .idle)
    }

    @Test func fixedDictationDoesNotReportDetectedLanguage() async {
        let controller = makeController()
        let called = Box(false)
        controller.onLanguageDetected = { _ in called.value = true }
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(!called.value)
    }

    @Test func transcriberIsChosenAtStartNotAtFinish() async {
        let other = FakeTranscriber()
        let useOther = Box(false)
        let first = transcriber
        let controller = makeController(provider: { _ in useOther.value ? other : first })
        controller.handle(en)
        useOther.value = true                // user switches engine mid-hold
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(first.languages.count == 1)
        #expect(other.languages.isEmpty)
        #expect(injector.injected == ["cleaned: hello world"])
    }

    @Test func releaseTailKeepsCapturingBriefly() async throws {
        let controller = makeController(releaseTail: .milliseconds(150))
        controller.handle(en)
        audio.emit([0.1])
        controller.handle(.finish)
        try await Task.sleep(for: .milliseconds(30))
        audio.emit([0.9])                    // the last syllable, after fn-up
        await controller.currentTask?.value
        #expect(transcriber.session.appended == [[0.1], [0.9]])
    }

    @Test func theLatestAudioFrameIsTrackedForTheWaveform() async {
        let controller = makeController()
        controller.handle(en)
        audio.emit(level: AudioLevel(level: 0.5, bands: [-40, -30]))
        audio.emit(level: AudioLevel(level: 0.7, bands: [-20, -35]))
        let latest = AudioLevel(level: 0.7, bands: [-20, -35])
        for _ in 0..<200 where controller.audioLevel != latest { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(controller.audioLevel == latest)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.audioLevel == .silent)
    }

    @Test func cancelDiscardsAudioAndInjectsNothing() async {
        let controller = makeController()
        controller.handle(en)
        audio.emit([0.1])
        controller.handle(.cancel)
        await controller.currentTask?.value
        #expect(controller.state == .idle)
        #expect(injector.injected.isEmpty)
        #expect(transcriber.session.cancelled)
    }

    @Test func switchLanguageRestartsTheRecordingInTheNewLanguage() async {
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }
        controller.handle(en)
        audio.emit([0.1])
        controller.handle(.switchLanguage(.fixed(.swedish)))
        // Let the first recording's task notice its stream ended: it must not finish the new one.
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!recorder.states.contains(.idle))
        #expect(controller.state == .listening)
        #expect(controller.currentChoice == .fixed(.swedish))
        audio.emit([0.2])
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(transcriber.languages == [.fixed(.english), .fixed(.swedish)])
        #expect(injector.injected.count == 1)
    }

    @Test func switchLanguageWhenNotListeningIsIgnored() async {
        let controller = makeController()
        controller.handle(.switchLanguage(.fixed(.swedish)))
        #expect(controller.state == .idle)
        #expect(transcriber.languages.isEmpty)
    }

    @Test func switchLanguagePassesTheNewChoiceToTheProvider() async {
        let choices = Box<[LanguageChoice]>([])
        let transcriber = transcriber
        let controller = makeController(provider: { choice in
            choices.value.append(choice)
            return transcriber
        })
        controller.handle(en)
        controller.handle(.switchLanguage(.fixed(.swedish)))
        controller.handle(.cancel)
        await controller.currentTask?.value
        #expect(choices.value == [.fixed(.english), .fixed(.swedish)])
    }

    @Test func recordUsesTheEngineThatProducedTheText() async {
        transcriber.session.engine = .parakeet   // FakeTranscriber itself reports .apple
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.first?.engine == .parakeet)
    }

    @Test func cleanerReceivesTheTranscriptLanguage() async {
        transcriber.session.language = .danish
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(cleaner.contexts.first?.language == .danish)
    }

    @Test func readinessIsJudgedForThisDictationsLanguage() async {
        transcriber.isReady = false                  // another ticked language is still downloading
        transcriber.readyChoices = [.fixed(.english)]
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(!recorder.states.contains(.preparingModel))
    }

    @Test func emptyTranscriptFailsWithNoSpeech() async {
        transcriber.session.result = .success("")
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.noSpeech))
        #expect(injector.injected.isEmpty)
    }

    @Test func transcriberErrorFails() async {
        transcriber.session.result = .failure(FakeError())
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        guard case .failed(.transcription) = controller.state else {
            Issue.record("expected transcription failure, got \(controller.state)")
            return
        }
    }

    /// A password field where the text would go: nothing is typed, but the dictation isn't lost
    /// either: it's copied (concealed), and the failure names the app.
    @Test func secureInputCopiesTheTextAndNamesTheApp() async {
        injector.error = .secureInputActive(app: "Microsoft Edge")
        let copier = FakeInjector()
        let controller = makeController(passwordFieldCopier: copier)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        // As said, not cleaned: a dictated password must paste exactly ("Hunter two." wouldn't log in).
        #expect(copier.injected == ["hello world"])
        #expect(controller.state == .failed(.secureInput(app: "Microsoft Edge", copied: true)))
    }

    @Test func secureInputWithoutACopierSaysSo() async {
        injector.error = .secureInputActive(app: nil)
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.secureInput(app: nil, copied: false)))
    }

    @Test func secureInputMessages() {
        #expect(DictationFailure.secureInput(app: "Microsoft Edge", copied: true).message
            == "Password field in Microsoft Edge — copied, press ⌘V")
        #expect(DictationFailure.secureInput(app: nil, copied: true).message == "Password field — copied, press ⌘V")
        #expect(DictationFailure.secureInput(app: "Microsoft Edge", copied: false).message
            == "Can't type into a password field in Microsoft Edge")
        #expect(DictationFailure.secureInput(app: nil, copied: false).message == "Can't type into a password field")
    }

    @Test func microphoneFailureFailsImmediately() {
        audio.failOnStart = true
        let controller = makeController()
        controller.handle(en)
        guard case .failed(.audio) = controller.state else {
            Issue.record("expected audio failure, got \(controller.state)")
            return
        }
    }

    @Test func startWhileBusyIsIgnored() async {
        transcriber.session.finishDelay = .milliseconds(100)
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        controller.handle(en)
        await controller.currentTask?.value
        #expect(audio.startCount == 1)
        #expect(injector.injected.count == 1)
        #expect(controller.state == .idle)
    }

    @Test func canStartAgainAfterFailure() async {
        transcriber.session.result = .success("")
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.noSpeech))
        controller.handle(en)
        #expect(controller.state == .listening)
        #expect(audio.startCount == 2)
    }

    @Test func audioBeforeSessionReadyIsStillTranscribed() async {
        transcriber.makeDelay = .milliseconds(80)
        let controller = makeController()
        controller.handle(en)
        audio.emit([0.1])
        audio.emit([0.2])
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(transcriber.session.appended == [[0.1], [0.2]])
        #expect(injector.injected == ["cleaned: hello world"])
    }

    @Test func showsPreparingModelWhenTranscriberIsNotReady() async {
        transcriber.isReady = false
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(recorder.states.contains(.preparingModel))
    }

    @Test func maxDurationAutoFinishes() async throws {
        let controller = makeController(maxDuration: .milliseconds(50))
        controller.handle(en)
        audio.emit([0.4])
        // The limit fires on its own timer: wait for it (up to 2 s under load).
        for _ in 0..<200 where controller.state == .listening { try await Task.sleep(for: .milliseconds(10)) }
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(controller.state == .idle)
    }

    @Test func finishOrCancelWhenIdleIsIgnored() {
        let controller = makeController()
        controller.handle(.finish)
        controller.handle(.cancel)
        #expect(controller.state == .idle)
        #expect(audio.startCount == 0)
    }

    @Test func strayCancelAndStartRightAfterFinishCannotStartSecondRecording() async {
        transcriber.makeDelay = .milliseconds(80)
        let controller = makeController()
        controller.handle(en)
        audio.emit([0.1])
        controller.handle(.finish)
        controller.handle(.cancel)
        controller.handle(en)
        await controller.currentTask?.value
        #expect(audio.startCount == 1)
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(controller.state == .idle)
    }

    @Test func captureEndingUnexpectedlyFinishesDictation() async throws {
        let controller = makeController()
        controller.handle(en)
        audio.emit([0.3])
        audio.stop()
        // The stream's end reaches the session task asynchronously: wait for it (up to 2 s under load).
        for _ in 0..<200 where controller.state == .listening { try await Task.sleep(for: .milliseconds(10)) }
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(controller.state == .idle)
    }

    @Test func startPrewarmsTheCleaner() async {
        let controller = makeController()
        controller.handle(en)
        #expect(cleaner.prewarmCount == 1)
        controller.handle(.cancel)
        await controller.currentTask?.value
    }

    /// 2.1 s of zeros (a muted mic): the badge says so while listening, and the failure says
    /// "Mic heard nothing" instead of "No speech detected".
    @Test func digitalSilenceIsAMicProblem() async throws {
        transcriber.session.result = .success("")
        let controller = makeController()
        controller.handle(en)
        audio.emit([Float](repeating: 0, count: 33_600))
        for _ in 0..<200 where !controller.micSilent { try await Task.sleep(for: .milliseconds(10)) }
        #expect(controller.micSilent)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.micSilent))
    }

    @Test func quietRoomWithNoWordsIsNoSpeech() async {
        transcriber.session.result = .success("")
        let controller = makeController()
        controller.handle(en)
        audio.emit([Float](repeating: 0.003, count: 33_600))
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.noSpeech))
        #expect(!controller.micSilent)
    }

    @Test func cleanupLeavingNothingIsNoSpeech() async {
        // Review I1: saying only "scratch that" must not paste an empty string.
        cleaner.output = "  \n"
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .failed(.noSpeech))
        #expect(injector.injected.isEmpty)
    }

    func recording(_ controller: DictationController) -> Box<[DictationRecord]> {
        let records = Box<[DictationRecord]>([])
        controller.onDictationFinished = { records.value.append($0) }
        return records
    }

    @Test func successfulDictationIsRecorded() async {
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.count == 1)
        let record = records.value[0]
        #expect(record.rawText == "hello world")
        #expect(record.finalText == "cleaned: hello world")
        #expect(record.pasted)
        #expect(record.appBundleID == "com.apple.TextEdit")
        #expect(record.language == .english)
        #expect(record.engine == .apple)
    }

    /// "Replace with what I said" needs the dictation as spoken (cleanup Off) next to the cleaned text.
    @Test func pastedDictationCarriesWhatWasSaid() async {
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.first?.plainText == "plain: hello world")
    }

    /// What was said uses the detected language's commands, like the cleanup did.
    @Test func plainTextUsesTheDetectedLanguage() async {
        let controller = makeController()
        _ = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(cleaner.plainContexts.map(\.language) == [.english])
        #expect(cleaner.plainContexts.first?.language == cleaner.contexts.first?.language)
    }

    @Test func failedPasteHasNoPlainText() async {
        injector.error = .eventCreationFailed
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.first?.plainText == nil)
    }

    @Test func failedPasteIsRecordedForRescue() async {
        injector.error = .eventCreationFailed
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.map(\.pasted) == [false])
        #expect(records.value.first?.finalText == "cleaned: hello world")
    }

    @Test func secureInputNoSpeechAndCancelAreNotRecorded() async {
        let controller = makeController()
        let records = recording(controller)

        injector.error = .secureInputActive(app: nil)
        controller.handle(en); controller.handle(.finish); await controller.currentTask?.value

        injector.error = nil
        transcriber.session.result = .success("")
        controller.handle(en); controller.handle(.finish); await controller.currentTask?.value

        controller.handle(en); controller.handle(.cancel); await controller.currentTask?.value
        #expect(records.value.isEmpty)
    }

    @Test func recordCallbackDoesNotAffectState() async {
        let controller = makeController()
        controller.onDictationFinished = { _ in }
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(controller.state == .idle)
        #expect(injector.injected == ["cleaned: hello world"])
    }

    @Test func recordCarriesSpokenDuration() async {
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        audio.emit(Array(repeating: 0, count: 16_000))
        audio.emit(Array(repeating: 0, count: 8_000))
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(records.value.first?.duration == 1.5)
    }

    /// History's Speed stats: each step's time, and release → paste covering them all.
    @Test func recordCarriesTheTimings() async throws {
        let controller = makeController()
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        let record = try #require(records.value.first)
        #expect(record.latency > 0)
        #expect(record.transcriptionTime > 0)
        #expect(record.cleanupTime > 0)
        #expect(record.latency >= record.transcriptionTime + record.cleanupTime)
    }

    // MARK: Hands-free

    @Test func lockOutsideListeningIsIgnored() {
        let controller = makeController()
        controller.handle(.lockHandsFree)
        #expect(!controller.isHandsFree)
        #expect(controller.state == .idle)
    }

    @Test func lockMarksTheDictationHandsFreeAndNotifies() {
        let controller = makeController()
        let changes = Box(0)
        controller.onChange = { _, _ in changes.value += 1 }
        controller.handle(en)
        let before = changes.value
        controller.handle(.lockHandsFree)
        #expect(controller.isHandsFree)
        #expect(changes.value > before)
        controller.handle(.cancel)
    }

    @Test(.timeLimit(.minutes(1))) func handsFreeSilenceFinishesAndPastes() async throws {
        let controller = makeController(silence: 0.05)
        controller.handle(en)
        controller.handle(.lockHandsFree)
        audio.emit([0.1])
        // Quiet levels until the silence is noticed: under load one late level isn't enough.
        while controller.currentTask == nil {
            audio.emitLevel(0.05)
            try await Task.sleep(for: .milliseconds(20))
        }
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(!controller.isHandsFree)
    }

    @Test func holdToTalkIgnoresSilence() async throws {
        let controller = makeController(silence: 0.05)
        controller.handle(en)
        audio.emitLevel(0.05)
        try await Task.sleep(for: .milliseconds(100))
        audio.emitLevel(0.05)
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.state == .listening)
        controller.handle(.cancel)
    }

    @Test func silenceOffNeverFinishes() async throws {
        let controller = makeController(silence: 0)
        controller.handle(en)
        controller.handle(.lockHandsFree)
        audio.emitLevel(0.05)
        try await Task.sleep(for: .milliseconds(100))
        audio.emitLevel(0.05)
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.state == .listening)
        controller.handle(.cancel)
        #expect(!controller.isHandsFree)
    }

    @Test func aNewDictationStartsNotHandsFree() async {
        let controller = makeController()
        controller.handle(en)
        controller.handle(.lockHandsFree)
        controller.handle(.finish)
        await controller.currentTask?.value
        controller.handle(en)
        #expect(!controller.isHandsFree)
        controller.handle(.cancel)
    }

    // MARK: Live preview

    @Test(.timeLimit(.minutes(1))) func previewIsForwardedWhileListening() async throws {
        let live = PreviewSession()
        transcriber.sessionOverride = live
        let controller = makeController()
        controller.handle(en)
        live.previewInput.yield("hello")
        while controller.preview != "hello" { try await Task.sleep(for: .milliseconds(10)) }
        controller.handle(.cancel)
    }

    @Test(.timeLimit(.minutes(1))) func previewClearsWhenListeningEnds() async throws {
        let live = PreviewSession()
        transcriber.sessionOverride = live
        let controller = makeController()
        controller.handle(en)
        live.previewInput.yield("hello")
        while controller.preview.isEmpty { try await Task.sleep(for: .milliseconds(10)) }
        controller.handle(.finish)
        #expect(controller.preview.isEmpty)
        await controller.currentTask?.value
        live.previewInput.yield("late words")
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.preview.isEmpty)
    }

    @Test func previewOffIsNotForwarded() async throws {
        let live = PreviewSession()
        transcriber.sessionOverride = live
        let controller = makeController(showPreview: false)
        controller.handle(en)
        live.previewInput.yield("hello")
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.preview.isEmpty)
        controller.handle(.cancel)
    }

    func runCommand(_ controller: DictationController) async {
        controller.handle(en)
        controller.handle(.makeCommand)
        audio.emit([0.1])
        controller.handle(.finish)
        await controller.currentTask?.value
    }

    @Test func commandEditsTheSelectionAndPastesIt() async {
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }
        let finished = Box(0)
        controller.onDictationFinished = { _ in finished.value += 1 }
        await runCommand(controller)
        #expect(editor.calls.map(\.instruction) == ["hello world"])
        #expect(editor.calls.map(\.text) == ["hey can u send it"])
        #expect(injector.injected == ["edited: hey can u send it"])
        #expect(cleaner.contexts.isEmpty)
        #expect(finished.value == 0)
        #expect(recorder.states == [.listening, .transcribing, .editing, .injecting, .idle])
    }

    @Test func commandWithoutSelectionWritesAtTheCursor() async {
        selection.text = nil
        let controller = makeController()
        let recorder = StateRecorder()
        controller.onChange = { state, _ in recorder.record(state) }
        let finished = Box(0)
        controller.onDictationFinished = { _ in finished.value += 1 }
        await runCommand(controller)
        #expect(editor.writes.map(\.instruction) == ["hello world"])
        #expect(editor.writes.map(\.context) == ["Can you come at 3?\n\n[cursor]"])
        #expect(editor.calls.isEmpty)
        #expect(injector.injected == ["written: hello world"])
        #expect(finished.value == 0)   // never in History
        #expect(recorder.states == [.listening, .transcribing, .writing, .injecting, .idle])
    }

    @Test func writingWithoutContextStillWrites() async {
        selection.text = nil
        selection.context = nil
        let controller = makeController()
        await runCommand(controller)
        #expect(editor.writes.count == 1)
        #expect(editor.writes.first?.context == nil)
        #expect(injector.injected == ["written: hello world"])
    }

    @Test(arguments: [(EditError.unavailable, DictationFailure.editUnavailable), (.failed, .writeFailed),
                      (.tooLong, .writeFailed), (.refused, .editRefused)])
    func writeErrorsBecomeFailures(error: EditError, failure: DictationFailure) async {
        selection.text = nil
        editor.error = error
        let controller = makeController()
        await runCommand(controller)
        #expect(controller.state == .failed(failure))
        #expect(injector.injected.isEmpty)
    }

    @Test func savedCommandBecomesTheInstruction() async {
        commandList.value = [SavedCommand(phrases: ["hello"], instruction: "Say hello formally.")]
        transcriber.session.result = .success("Hello, and shorter")
        let controller = makeController()
        await runCommand(controller)
        #expect(editor.calls.map(\.instruction) == ["Say hello formally. Also: shorter"])
        selection.text = nil
        await runCommand(controller)
        #expect(editor.writes.map(\.instruction) == ["Say hello formally. Also: shorter"])
    }

    @Test func writingInASecureFieldReadsNothing() async {
        selection.text = nil
        let controller = DictationController(
            audio: audio, transcriber: { [transcriber] _ in transcriber }, cleaner: cleaner, injector: injector,
            selection: selection, editor: editor, secureInput: { SecureInputBlock(app: "Microsoft Edge") },
            noticeDuration: .seconds(60), releaseTail: .zero)
        await runCommand(controller)
        #expect(controller.state == .failed(.secureInput(app: "Microsoft Edge", copied: false)))
        #expect(selection.contextReads == 0)
        #expect(editor.writes.isEmpty)
    }

    @Test(arguments: [(EditError.unavailable, DictationFailure.editUnavailable),
                      (.tooLong, .selectionTooLong), (.failed, .editFailed), (.refused, .editRefused)])
    func editErrorsBecomeFailures(error: EditError, failure: DictationFailure) async {
        editor.error = error
        let controller = makeController()
        await runCommand(controller)
        #expect(controller.state == .failed(failure))
        #expect(injector.injected.isEmpty)
    }

    @Test func makeCommandOutsideListeningIsIgnored() async {
        let controller = makeController()
        controller.handle(.makeCommand)
        #expect(!controller.isCommand)
    }

    @Test func nextDictationIsNotACommand() async {
        let controller = makeController()
        await runCommand(controller)
        controller.handle(en)
        #expect(!controller.isCommand)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected.last == "cleaned: hello world")
    }

    @Test func commandSurvivesLanguageSwitch() async {
        let controller = makeController()
        controller.handle(en)
        controller.handle(.makeCommand)
        controller.handle(.switchLanguage(.fixed(.swedish)))
        #expect(controller.isCommand)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected == ["edited: hey can u send it"])
    }

    @Test func cancelledCommandResets() async {
        let controller = makeController()
        controller.handle(en)
        controller.handle(.makeCommand)
        controller.handle(.cancel)
        #expect(!controller.isCommand)
    }

    @Test func commandInASecureFieldSaysSo() async {
        let controller = DictationController(
            audio: audio, transcriber: { [transcriber] _ in transcriber }, cleaner: cleaner, injector: injector,
            selection: selection, editor: editor, secureInput: { SecureInputBlock(app: "Microsoft Edge") },
            noticeDuration: .seconds(60), releaseTail: .zero)
        await runCommand(controller)
        #expect(controller.state == .failed(.secureInput(app: "Microsoft Edge", copied: false)))
        #expect(selection.reads == 0)
        #expect(editor.calls.isEmpty)
    }

    // MARK: Waiting for a model, and the app changing meanwhile

    /// Lets the finishing task run up to its first await.
    private func settle() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test func fnTapWhilePreparingModelCancelsAndInjectsNothing() async {
        transcriber.isReady = false
        transcriber.holdMake = true                  // an asset download that ignores cancellation
        let controller = makeController()
        controller.handle(en)
        audio.emit([0.1])
        controller.handle(.finish)
        let finishing = controller.currentTask
        await settle()
        #expect(controller.state == .preparingModel)
        // A quick fn tap arrives as start + cancel.
        controller.handle(en)
        controller.handle(.cancel)
        #expect(controller.state == .idle)
        #expect(audio.startCount == 1)
        transcriber.releaseMake()
        await finishing?.value
        #expect(injector.injected.isEmpty)
        #expect(controller.state == .idle)
        #expect(transcriber.session.cancelled)
    }

    @Test func strayCancelWhilePreparingModelWithoutFnIsIgnored() async {
        transcriber.isReady = false
        transcriber.holdMake = true
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        let finishing = controller.currentTask
        await settle()
        controller.handle(.cancel)
        #expect(controller.state == .preparingModel)
        transcriber.releaseMake()
        await finishing?.value
        #expect(injector.injected == ["cleaned: hello world"])
    }

    @Test func cancelledWaitDoesNotDisturbTheNextDictation() async {
        transcriber.isReady = false
        transcriber.holdMake = true
        let controller = makeController()
        controller.handle(en)
        controller.handle(.finish)
        let finishing = controller.currentTask
        await settle()
        controller.handle(en)
        controller.handle(.cancel)
        transcriber.isReady = true
        controller.handle(en)                        // a new dictation while the old wait is still stuck
        #expect(controller.state == .listening)
        transcriber.releaseMake()
        await finishing?.value
        #expect(controller.state == .listening)
        #expect(injector.injected.isEmpty)
        controller.handle(.cancel)
        await controller.currentTask?.value
    }

    /// Cancelled during the release tail, before the session is awaited: the old dictation must not
    /// stop or steal the recording started right after.
    @Test func cancelDuringTheReleaseTailLeavesTheNextRecordingAlone() async throws {
        transcriber.isReady = false
        let controller = makeController(releaseTail: .milliseconds(100))
        controller.handle(en)
        controller.handle(.finish)
        let finishing = controller.currentTask
        controller.handle(en)
        controller.handle(.cancel)
        #expect(controller.state == .idle)
        transcriber.isReady = true
        controller.handle(en)
        await finishing?.value
        try await Task.sleep(for: .milliseconds(50))
        #expect(controller.state == .listening)
        audio.emit([0.7])
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(transcriber.session.appended.last == [0.7])
    }

    @Test func appChangedMeanwhileCopiesInsteadOfPasting() async {
        let copier = FakeInjector()
        let controller = makeController(frontmostApp: { "com.apple.Safari" }, copier: copier)
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected.isEmpty)
        #expect(copier.injected == ["cleaned: hello world"])
        #expect(controller.copiedInsteadOfPasting)
        #expect(controller.state == .idle)
        #expect(records.value.map(\.pasted) == [true])   // like "Copy to clipboard only": the text was delivered
    }

    /// Dictated into a password field, then the user switched apps: the text is no plain copy in
    /// History, but the concealed password-field copy, like a refused paste.
    @Test func appChangedAfterAPasswordFieldUsesTheConcealedCopy() async {
        let copier = FakeInjector(), passwordCopier = FakeInjector()
        let controller = makeController(frontmostApp: { "com.apple.Safari" }, copier: copier,
                                        passwordFieldCopier: passwordCopier,
                                        secureInput: { SecureInputBlock(app: "Microsoft Edge") })
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(copier.injected.isEmpty)
        #expect(passwordCopier.injected == ["hello world"])
        #expect(records.value.isEmpty)
        #expect(controller.state == .failed(.secureInput(app: "Microsoft Edge", copied: true)))
    }

    /// Secure input on with a field Accessibility can't read is no known password field: the app
    /// change copies the cleaned text as usual.
    @Test func appChangedWithAnUnknownFieldCopiesAsUsual() async {
        let copier = FakeInjector(), passwordCopier = FakeInjector()
        let controller = makeController(frontmostApp: { "com.apple.Safari" }, copier: copier,
                                        passwordFieldCopier: passwordCopier,
                                        secureInput: { SecureInputBlock(app: "Microsoft Edge", certain: false) })
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(copier.injected == ["cleaned: hello world"])
        #expect(passwordCopier.injected.isEmpty)
    }

    /// A fn+⌃ command started in a password field, then the app changed: the output gets the
    /// concealed copy too.
    @Test func commandAfterAPasswordFieldUsesTheConcealedCopyWhenTheAppChanged() async {
        let copier = FakeInjector(), passwordCopier = FakeInjector()
        let calls = Box(0)
        let controller = makeController(frontmostApp: { "com.apple.Safari" }, copier: copier,
                                        passwordFieldCopier: passwordCopier,
                                        secureInput: {
                                            calls.value += 1
                                            return calls.value == 1 ? SecureInputBlock(app: "Microsoft Edge") : nil
                                        })
        await runCommand(controller)
        #expect(copier.injected.isEmpty)
        #expect(passwordCopier.injected.count == 1)
        #expect(controller.state == .failed(.secureInput(app: "Microsoft Edge", copied: true)))
    }

    /// Started in a password field, same app ("Copy to clipboard only" never checks secure input
    /// itself): the concealed copy, never the output injector or History.
    @Test func startedInAPasswordFieldNeverReachesTheInjector() async {
        let passwordCopier = FakeInjector()
        let controller = makeController(passwordFieldCopier: passwordCopier,
                                        secureInput: { SecureInputBlock(app: "Safari") })
        let records = recording(controller)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected.isEmpty)
        #expect(passwordCopier.injected == ["hello world"])
        #expect(records.value.isEmpty)
    }

    @Test func sameAppPastesAsUsual() async {
        let copier = FakeInjector()
        let controller = makeController(frontmostApp: { "com.apple.TextEdit" }, copier: copier)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
        #expect(copier.injected.isEmpty)
        #expect(!controller.copiedInsteadOfPasting)
    }

    @Test func unknownFrontmostAppPastesAsUsual() async {
        let copier = FakeInjector()
        let controller = makeController(frontmostApp: { nil }, copier: copier)
        controller.handle(en)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected == ["cleaned: hello world"])
    }

    @Test func commandOutputIsCopiedWhenTheAppChanged() async {
        let copier = FakeInjector()
        let controller = makeController(frontmostApp: { "com.apple.Safari" }, copier: copier)
        controller.handle(en)
        controller.handle(.makeCommand)
        controller.handle(.finish)
        await controller.currentTask?.value
        #expect(injector.injected.isEmpty)
        #expect(copier.injected == ["edited: hey can u send it"])
        #expect(controller.copiedInsteadOfPasting)
    }
}
