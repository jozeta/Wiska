import Core
import Testing
@testable import Cleanup

/// "Replace with what I said": the dictation at cleanup level Off, whatever the level is.
@MainActor
struct CleanupPipelinePlainTests {
    @Test func plainAppliesCommandsAndMarksButKeepsFillers() {
        let rewriter = FakeRewriter()
        let pipeline = CleanupPipeline(level: { .polished }, rewriter: rewriter)
        let context = DictationContext(language: .english, enabledLanguages: [.english])
        let plain = pipeline.plain("um hello comma world new line bye", context: context)
        #expect(plain == "um hello, world\nbye")
        #expect(rewriter.calls.isEmpty)
    }

    @Test func plainExpandsSnippets() {
        let snippet = Snippet(phrases: ["insert my address"], text: "Storgatan 1")
        let pipeline = CleanupPipeline(level: { .light }, rewriter: FakeRewriter(), snippets: { [snippet] })
        let plain = pipeline.plain("send it to insert my address", context: DictationContext(language: .english,
                                                                                            enabledLanguages: [.english]))
        #expect(plain.contains("Storgatan 1"))
    }

    @Test func plainMatchesCleanAtLevelOff() async throws {
        let off = CleanupPipeline(level: { .off }, rewriter: FakeRewriter())
        let polished = CleanupPipeline(level: { .polished }, rewriter: FakeRewriter())
        let context = DictationContext(language: .swedish, enabledLanguages: [.swedish])
        let text = "eh jag kommer imorgon punkt ny rad hej"
        #expect(polished.plain(text, context: context) == (try await off.clean(text, context: context)))
    }
}
