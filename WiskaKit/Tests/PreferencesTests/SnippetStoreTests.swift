import Core
import Foundation
import Testing
@testable import Preferences

@MainActor
struct SnippetStoreTests {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("snippets-\(UUID().uuidString).json")

    @Test func addsUpdatesRemovesAndPersists() {
        let store = SnippetStore(url: url)
        let snippet = Snippet(phrases: ["insert my signature", "infoga min signatur"], text: "Best regards,\nJohan")
        store.add(snippet)
        var edited = snippet
        edited.text = "Cheers,\nJohan"
        store.update(edited)
        #expect(SnippetStore(url: url).snippets == [edited])
        store.remove(id: snippet.id)
        #expect(SnippetStore(url: url).snippets.isEmpty)
    }

    @Test func corruptFileIsSetAside() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snippets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("snippets.json")
        try Data("not json".utf8).write(to: url)
        #expect(SnippetStore(url: url).snippets.isEmpty)
        let asides = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("snippets.corrupt-") }
        #expect(asides.count == 1)
    }

    /// A second unreadable file never replaces the first one's backup.
    @Test func successiveCorruptFilesKeepEveryBackup() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snippets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("snippets.json")
        try Data("first".utf8).write(to: url)
        _ = SnippetStore(url: url)
        try Data("second".utf8).write(to: url)
        _ = SnippetStore(url: url)
        let asides = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasPrefix("snippets.corrupt-") }
        let contents = try Set(asides.map { try String(contentsOf: dir.appendingPathComponent($0), encoding: .utf8) })
        #expect(contents == ["first", "second"])
    }

    /// When the unreadable file can't be moved aside, edits are never saved over it.
    @Test func unmovableCorruptFileIsNeverOverwritten() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snippets-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("snippets.json")
        try Data("not json".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        let store = SnippetStore(url: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        store.add(Snippet(phrases: ["sig"], text: "x"))
        #expect(try String(contentsOf: url, encoding: .utf8) == "not json")
    }

    /// A snippet left without a name and text (an abandoned "Add Snippet") is removed.
    @Test func emptySnippetIsRemoved() {
        let store = SnippetStore(url: url)
        let blank = Snippet(phrases: [], text: "")
        let kept = Snippet(phrases: ["insert sig"], text: "x")
        store.add(blank)
        store.add(kept)
        store.removeIfEmpty(id: blank.id)
        store.removeIfEmpty(id: kept.id)
        #expect(SnippetStore(url: url).snippets == [kept])
    }
}
