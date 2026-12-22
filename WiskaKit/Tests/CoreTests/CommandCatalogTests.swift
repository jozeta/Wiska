import Testing
@testable import Core

/// What Can I Say?: built from the language rules themselves, so it can't go out of date.
struct CommandCatalogTests {
    @Test(arguments: Language.allCases)
    func everyLanguageHasEditingPunctuationAndLists(language: Language) {
        let sections = CommandCatalog.sections(for: language, snippets: [], commands: [])
        #expect(sections.map(\.title) == ["Editing", "Punctuation", "Lists"])
        let editing = sections[0].entries.flatMap(\.phrases)
        #expect(editing.contains(language.rules.newLine[0]))
        #expect(editing.contains(language.rules.newParagraph[0]))
        #expect(editing.contains(language.rules.scratchThat[0]))
        #expect(sections[1].entries.count == language.rules.spokenMarks.count)
        #expect(!sections[2].entries.isEmpty)
    }

    @Test func punctuationSaysWhichMarkItTypes() {
        let punctuation = CommandCatalog.sections(for: .english, snippets: [], commands: [])[1]
        let comma = punctuation.entries.first { $0.phrases.contains("comma") }
        #expect(comma?.meaning == "Types ,")
    }

    @Test func snippetsAndCommandsAppearWhenThereAreSome() {
        let snippet = Snippet(phrases: ["insert my address"], text: "Storgatan 1\n111 22 Stockholm")
        let command = SavedCommand(phrases: ["formal"], instruction: "Rewrite in a formal, polite tone.")
        let sections = CommandCatalog.sections(for: .english, snippets: [snippet], commands: [command])
        #expect(sections.map(\.title) == ["Editing", "Punctuation", "Lists", "Snippets", "Commands (fn+⌃)"])
        #expect(sections[3].entries == [CatalogEntry(phrases: ["insert my address"], meaning: "Storgatan 1 …")])
        #expect(sections[4].entries == [CatalogEntry(phrases: ["formal"], meaning: "Rewrite in a formal, polite tone.")])
    }

    @Test func searchIgnoresCaseAndAccents() {
        let sections = CommandCatalog.sections(for: .swedish, snippets: [], commands: [])
        let found = CommandCatalog.filter(sections, query: "KOMMA")
        #expect(found.map(\.title) == ["Punctuation"])
        #expect(found[0].entries.allSatisfy { $0.phrases.contains { $0.lowercased().contains("komma") } })

        let french = CommandCatalog.sections(for: .french, snippets: [], commands: [])
        #expect(CommandCatalog.filter(french, query: "efface ca").first?.entries.first?.phrases == ["efface ça"])
    }

    @Test func searchMatchesMeanings() {
        let sections = CommandCatalog.sections(for: .english, snippets: [], commands: [])
        #expect(CommandCatalog.filter(sections, query: "types ?").first?.entries.isEmpty == false)
    }

    @Test func emptySearchKeepsEverything() {
        let sections = CommandCatalog.sections(for: .german, snippets: [], commands: [])
        #expect(CommandCatalog.filter(sections, query: "  ") == sections)
    }

    @Test func noMatchLeavesNoSections() {
        let sections = CommandCatalog.sections(for: .english, snippets: [], commands: [])
        #expect(CommandCatalog.filter(sections, query: "zzzz").isEmpty)
    }
}
