import Core
import Foundation
import Testing
@testable import Preferences

@MainActor
struct DictionaryStoreTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("dict-\(UUID().uuidString)")
    var url: URL { dir.appendingPathComponent("dictionary.json") }

    @Test func startsEmptyWithoutAFile() {
        #expect(DictionaryStore(url: url).dictionary == PersonalDictionary())
    }

    @Test func editsPersistAcrossInstances() {
        let store = DictionaryStore(url: url)
        store.addWord("  Kvarnholmen ")
        store.addWord("kvarnholmen")
        store.addWord("Jozeta")
        store.addReplacement(heard: "secure whisper", written: "SecureWispr")
        store.removeWords(at: IndexSet(integer: 1))

        let reloaded = DictionaryStore(url: url)
        #expect(reloaded.dictionary.words == ["Kvarnholmen"])
        #expect(reloaded.dictionary.replacements.map(\.written) == ["SecureWispr"])

        reloaded.removeReplacement(id: reloaded.dictionary.replacements[0].id)
        #expect(DictionaryStore(url: url).dictionary.replacements.isEmpty)
    }

    @Test func corruptFileIsKeptAsideNotOverwritten() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: url)
        let store = DictionaryStore(url: url)
        #expect(store.dictionary == PersonalDictionary())
        let asides = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("dictionary.corrupt-") }
        #expect(asides.count == 1)
        let aside = dir.appendingPathComponent(try #require(asides.first))
        #expect(try String(contentsOf: aside, encoding: .utf8) == "{not json")
    }

    /// A second unreadable file never replaces the first one's backup.
    @Test func successiveCorruptFilesKeepEveryBackup() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{first".utf8).write(to: url)
        _ = DictionaryStore(url: url)
        try Data("{second".utf8).write(to: url)
        _ = DictionaryStore(url: url)
        let asides = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("dictionary.corrupt-") }
        let contents = try Set(asides.map { try String(contentsOf: dir.appendingPathComponent($0), encoding: .utf8) })
        #expect(contents == ["{first", "{second"])
    }

    /// When the unreadable file can't be moved aside, edits are never saved over it.
    @Test func unmovableCorruptFileIsNeverOverwritten() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: dir.path)
        let store = DictionaryStore(url: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: dir.path)
        store.addWord("Kvarnholmen")
        #expect(try String(contentsOf: url, encoding: .utf8) == "{not json")
    }
}
