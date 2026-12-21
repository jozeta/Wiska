import Foundation
import Testing
@testable import Core

/// wiska:// links (Raycast, Alfred, a web page): they only open windows. A web page can open
/// a link, so a link that pasted would put your last dictation into that page.
struct WiskaLinkTests {
    @Test(arguments: [
        ("wiska://transcribe", WiskaLink.transcribe),
        ("wiska://what-can-i-say", .whatCanISay),
        ("wiska://settings", .settings),
    ])
    func eachLinkParses(text: String, link: WiskaLink) {
        #expect(WiskaLink(url: URL(string: text)!) == link)
    }

    @Test func caseSlashesAndQueriesDontMatter() {
        #expect(WiskaLink(url: URL(string: "WISKA://Transcribe/")!) == .transcribe)
        #expect(WiskaLink(url: URL(string: "wiska://settings?tab=general")!) == .settings)
        #expect(WiskaLink(url: URL(string: "wiska:what-can-i-say")!) == .whatCanISay)
    }

    @Test func otherLinksAreIgnored() {
        #expect(WiskaLink(url: URL(string: "https://settings")!) == nil)
        #expect(WiskaLink(url: URL(string: "wiska://dictate")!) == nil)   // never starts the mic
        #expect(WiskaLink(url: URL(string: "wiska://")!) == nil)
        #expect(WiskaLink(url: URL(string: "wiska://settings/extra")!) == nil)
    }

    /// The page in front would receive the paste: no link pastes.
    @Test func noLinkPastes() {
        #expect(WiskaLink(url: URL(string: "wiska://paste-last")!) == nil)
        #expect(WiskaLink(url: URL(string: "wiska://paste-what-i-said")!) == nil)
    }
}
