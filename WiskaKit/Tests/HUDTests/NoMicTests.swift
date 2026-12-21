import Core
import Testing
@testable import HUD

/// A dead microphone is shown by every theme that shows text, not only in the notch's badge.
@MainActor
struct NoMicTests {
    let silent = HUDContent.listening(audio: .silent, badge: "Edit", preview: "", handsFree: false,
                                      isCommand: true, micSilent: true)

    @Test func clippySaysTheMicIsSilent() {
        let speech = ClippyController.speech(for: silent, mood: .listening(command: true), lastText: "")
        #expect(speech.status == HUDContent.noMicText)
        #expect(speech.isError)
    }

    @Test func theNotchBadgeSaysNoMic() {
        #expect(HUDContent.badgeText(badge: "AUTO", micSilent: true) == "NO MIC")
        #expect(HUDContent.badgeText(badge: "AUTO", micSilent: false) == "AUTO")
    }
}
