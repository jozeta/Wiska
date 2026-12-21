import Foundation
import Testing
@testable import Core

/// wiska:// links (Raycast, Alfred, a web page): they paste or open windows, never the mic.
struct WiskaLinkTests {
    @Test(arguments: [
        ("wiska://paste-last", WiskaLink.pasteLast),
        ("wiska://paste-what-i-said", .pasteWhatISaid),
        ("wiska://transcribe", .transcribe),
        ("wiska://what-can-i-say", .whatCanISay),
        ("wiska://settings", .settings),
    ])
    func eachLinkParses(text: String, link: WiskaLink) {
        #expect(WiskaLink(url: URL(string: text)!) == link)
    }

    @Test func caseSlashesAndQueriesDontMatter() {
        #expect(WiskaLink(url: URL(string: "WISKA://Paste-Last/")!) == .pasteLast)
        #expect(WiskaLink(url: URL(string: "wiska://settings?tab=general")!) == .settings)
        #expect(WiskaLink(url: URL(string: "wiska:what-can-i-say")!) == .whatCanISay)
    }

    @Test func otherLinksAreIgnored() {
        #expect(WiskaLink(url: URL(string: "https://paste-last")!) == nil)
        #expect(WiskaLink(url: URL(string: "wiska://dictate")!) == nil)   // never starts the mic
        #expect(WiskaLink(url: URL(string: "wiska://")!) == nil)
        #expect(WiskaLink(url: URL(string: "wiska://paste-last/extra")!) == nil)
    }
}
