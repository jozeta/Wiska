import Testing
@testable import Core

/// A file name handed over by Shortcuts becomes a name inside Wiska's temporary folder, never a path.
struct SafeFileNameTests {
    @Test func plainNameStays() {
        #expect(SafeFileName.make("memo.m4a") == "memo.m4a")
    }

    @Test(arguments: ["../../Library/x.m4a", "/etc/x.m4a", "a/b/x.m4a"])
    func pathsKeepOnlyTheirLastPart(name: String) {
        #expect(SafeFileName.make(name) == "x.m4a")
    }

    @Test(arguments: ["", ".", "..", "/", "a/..", ".hidden/"])
    func nothingUsableBecomesAudio(name: String) {
        #expect(SafeFileName.make(name) == "audio")
    }

    @Test func separatorsInsideANameAreReplaced() {
        #expect(SafeFileName.make("a:b\u{0}c.wav") == "a_b_c.wav")
    }
}
