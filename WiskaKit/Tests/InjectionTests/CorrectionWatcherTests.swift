import Core
import Testing
@testable import Injection

@MainActor
struct CorrectionWatcherTests {
    /// Reads a scripted field: (element id, text) per read.
    final class Field {
        var reads: [(Int, String)?]
        private(set) var readCount = 0
        init(_ reads: [(Int, String)?]) { self.reads = reads }
        func next() -> (Int, String)? {
            readCount += 1
            return reads.count > 1 ? reads.removeFirst() : reads.first ?? nil
        }
    }

    @Test func reportsTheFieldBeforeAndAfterWhenTimeRunsOut() async {
        // The fix is there from the second read on, so however slowly the reads come, the watch
        // sees it before time runs out.
        let field = Field([(1, "I tried Wisca."), (1, "I tried Wiska.")])
        var reported: (String, String)?
        let watcher = CorrectionWatcher(read: { field.next() }, settle: .milliseconds(1),
                                        interval: .milliseconds(5), duration: .milliseconds(60))
        watcher.watch { reported = ($0, $1) }
        #expect(await waitUntil { reported != nil })
        #expect(reported?.0 == "I tried Wisca.")
        #expect(reported?.1 == "I tried Wiska.")
    }

    /// "Replace with what I said" rewrites the field itself: that's no correction to report.
    @Test func cancelEndsTheWatchWithoutAReport() async {
        let field = Field([(1, "their"), (1, "there")])
        var reported: (String, String)?
        let watcher = CorrectionWatcher(read: { field.next() }, settle: .milliseconds(1),
                                        interval: .milliseconds(5), duration: .seconds(10))
        watcher.watch { reported = ($0, $1) }
        try? await Task.sleep(for: .milliseconds(40))
        watcher.cancel()
        watcher.finish()
        #expect(reported == nil)
    }

    @Test func movingToAnotherFieldEndsTheWatch() async {
        let field = Field([(1, "a Wisca"), (1, "a Wiska"), (2, "elsewhere")])
        var reported: (String, String)?
        let watcher = CorrectionWatcher(read: { field.next() }, settle: .milliseconds(1),
                                        interval: .milliseconds(5), duration: .seconds(10))
        watcher.watch { reported = ($0, $1) }
        #expect(await waitUntil { reported != nil })
        #expect(reported?.1 == "a Wiska")
    }

    @Test func aNewDictationEndsTheWatchAtOnce() async {
        let field = Field([(1, "x Wisca"), (1, "x Wiska")])
        var reported: (String, String)?
        let watcher = CorrectionWatcher(read: { field.next() }, settle: .milliseconds(1),
                                        interval: .milliseconds(5), duration: .seconds(10))
        watcher.watch { reported = ($0, $1) }
        // The first read is "before", the second the fix.
        #expect(await waitUntil { field.readCount >= 2 })
        #expect(reported == nil)   // still watching: the watch lasts ten seconds
        watcher.finish()
        #expect(reported?.1 == "x Wiska")
    }
}
