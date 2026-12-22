import Foundation

/// One thing to say, and what it does.
public struct CatalogEntry: Sendable, Equatable, Hashable {
    public let phrases: [String]
    public let meaning: String

    public init(phrases: [String], meaning: String) {
        self.phrases = phrases
        self.meaning = meaning
    }
}

public struct CatalogSection: Sendable, Equatable, Identifiable {
    public let title: String
    public let entries: [CatalogEntry]
    public var id: String { title }
}

/// Everything a dictation understands, for "What Can I Say?": read from the language's own
/// rules, the user's snippets and saved commands, so the list is always what Wiska does.
public enum CommandCatalog {
    /// List starters shown: enough to see the pattern.
    static let listItemsShown = 3

    public static func sections(for language: Language, snippets: [Snippet],
                                commands: [SavedCommand]) -> [CatalogSection] {
        let rules = language.rules
        var sections = [
            CatalogSection(title: "Editing", entries: [
                CatalogEntry(phrases: rules.newLine, meaning: "Starts a new line"),
                CatalogEntry(phrases: rules.newParagraph, meaning: "Starts a new paragraph"),
                CatalogEntry(phrases: rules.scratchThat, meaning: "Removes everything said before it"),
                CatalogEntry(phrases: rules.deleteSentence, meaning: "Removes the sentence said before it"),
            ].filter { !$0.phrases.isEmpty }),
            CatalogSection(title: "Punctuation", entries: rules.spokenMarks.map {
                CatalogEntry(phrases: $0.phrases, meaning: "Types \($0.mark)")
            }),
            CatalogSection(title: "Lists", entries: language.formatRules.listMarkers.prefix(listItemsShown)
                .enumerated().map { index, phrases in
                    CatalogEntry(phrases: phrases, meaning: "Starts item \(index + 1) of a numbered list")
                }),
        ]
        if !snippets.isEmpty {
            sections.append(CatalogSection(title: "Snippets", entries: snippets.map {
                CatalogEntry(phrases: $0.phrases, meaning: firstLine(of: $0.text))
            }))
        }
        if !commands.isEmpty {
            sections.append(CatalogSection(title: "Commands (fn+⌃)", entries: commands.map {
                CatalogEntry(phrases: $0.phrases, meaning: $0.instruction)
            }))
        }
        return sections
    }

    /// The sections with only the entries whose phrases or meaning contain `query`, ignoring
    /// case and accents; empty sections are left out. A blank query keeps everything.
    public static func filter(_ sections: [CatalogSection], query: String) -> [CatalogSection] {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return sections }
        func matches(_ text: String) -> Bool {
            text.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        return sections.compactMap { section in
            let entries = section.entries.filter { $0.phrases.contains(where: matches) || matches($0.meaning) }
            return entries.isEmpty ? nil : CatalogSection(title: section.title, entries: entries)
        }
    }

    private static func firstLine(of text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard let first = lines.first else { return "" }
        return lines.count > 1 ? "\(first) …" : String(first)
    }
}
