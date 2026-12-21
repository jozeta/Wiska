import Core
import Foundation

/// Spoken formatting commands, applied deterministically before any model sees the text.
public enum VoiceCommands {
    /// Trailing punctuation/space the transcriber puts around a spoken command.
    private static let trailing = "[\\s,.;:!?]*"

    /// A determiner right before a phrase means prose ("a new line of products", "en ny rad i
    /// tabellen"), and an infinitive marker before "scratch that" too ("need to scratch that itch").
    public static func apply(_ text: String, rules: LanguageRules = .default) -> String {
        var result = text
        if let cut = commandMatches(rules.scratchThat, in: result,
                                    blockedAfter: rules.determiners.union(rules.infinitiveMarkers))
            .last?.upperBound {
            result = String(result[cut...])
        }
        result = deleteSentences(rules.deleteSentence, in: result,
                                 blockedAfter: rules.determiners.union(rules.infinitiveMarkers),
                                 abbreviations: rules.abbreviations)
        result = punctuate(result, marks: rules.spokenMarks, determiners: rules.determiners)
        result = replace(rules.newParagraph, in: result, with: "\n\n", blockedAfter: rules.determiners)
        result = replace(rules.newLine, in: result, with: "\n", blockedAfter: rules.determiners)
        // Trim spaces only: a trailing "\n" from a final "new line" is intentional.
        return result.trimmingCharacters(in: .whitespaces)
    }

    /// Whole-word, case-insensitive alternation; words may be separated by spaces or commas.
    /// An apostrophe also matches the typographic one ("point d’interrogation").
    private static func pattern(_ phrases: [String]) -> String {
        let alternatives = phrases.map { phrase in
            phrase.split(separator: " ")
                .map { NSRegularExpression.escapedPattern(for: String($0)).replacingOccurrences(of: "'", with: "['’]") }
                .joined(separator: "[\\s,]+")
        }
        return "\\b(?:" + alternatives.joined(separator: "|") + ")\\b"
    }

    /// Ranges of command matches (leading spaces/commas + phrase + trailing punctuation),
    /// skipping matches whose preceding word marks them as ordinary prose.
    /// `adjectives` block too, but only after one of `determiners` or another adjective.
    private static func commandMatches(_ phrases: [String], in text: String, blockedAfter blocked: Set<String>,
                                       adjectives: Set<String> = [], determiners: Set<String> = []) -> [Range<String.Index>] {
        let regex = try! NSRegularExpression(pattern: "[ \\t,]*" + pattern(phrases) + trailing, // swiftlint:disable:this force_try -- pattern built from fixed phrases
                                             options: [.caseInsensitive])
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let before = text[..<range.lowerBound]
            let previous = before.split(whereSeparator: { $0.isWhitespace }).suffix(2)
                .map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
            // A sentence boundary right before the phrase always allows the command.
            let afterSentenceEnd = before.last.map { ".!?\n".contains($0) } ?? true
            if !afterSentenceEnd, let previousWord = previous.last {
                if blocked.contains(previousWord) { return nil }
                // "a long period", "a long time period": the adjective follows a determiner or another one.
                if adjectives.contains(previousWord), previous.count == 2,
                   determiners.contains(previous[0]) || adjectives.contains(previous[0]) || blocked.contains(previous[0]) { return nil }
            }
            return range
        }
    }

    /// "I like cats. I hate dogs. Delete last sentence." → "I like cats.": each command removes
    /// itself and the sentence before it, left to right.
    private static func deleteSentences(_ phrases: [String], in text: String, blockedAfter blocked: Set<String>,
                                        abbreviations: Abbreviations) -> String {
        guard !phrases.isEmpty else { return text }
        var result = text
        while let command = commandMatches(phrases, in: result, blockedAfter: blocked).first {
            let before = result[..<command.lowerBound]
            // The sentence's own closing mark isn't its start: skip it, then find the one before.
            let body = before.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ".!?")))
            let start = sentenceStart(in: body, abbreviations: abbreviations)
            let kept = String(body[..<start]).trimmingCharacters(in: .whitespaces)
            let rest = String(result[command.upperBound...]).trimmingCharacters(in: .whitespaces)
            result = [kept, rest].filter { !$0.isEmpty }.joined(separator: " ")
        }
        return result
    }

    /// Where the last sentence in `body` starts: after the last newline, or after a .!? that is
    /// followed by whitespace and doesn't close one of the language's abbreviations ("3.5",
    /// "Dr. Smith" don't count).
    private static func sentenceStart(in body: String, abbreviations: Abbreviations) -> String.Index {
        var index = body.endIndex
        while index > body.startIndex {
            let current = body.index(before: index)
            defer { index = current }
            let character = body[current]
            if character == "\n" { return index }
            guard ".!?".contains(character), index < body.endIndex, body[index].isWhitespace else { continue }
            if character == "." {
                let wordStart = body[..<current].lastIndex(where: \.isWhitespace).map(body.index(after:)) ?? body.startIndex
                let word = body[wordStart...current].trimmingCharacters(in: CharacterSet(charactersIn: "(\"'“‘«"))
                let next = body[index...].drop(while: \.isWhitespace).prefix { !$0.isWhitespace }
                if abbreviations.contains(word, before: next) { continue }
            }
            return index
        }
        return body.startIndex
    }

    /// "Hello comma how are you question mark" → "Hello, how are you?". Longer phrases first
    /// ("point-virgule" before "point"); a sentence mark capitalises the next word.
    private static func punctuate(_ text: String, marks: [SpokenMark], determiners: Set<String>) -> String {
        var result = text
        let ordered = marks.flatMap { mark in mark.phrases.map { (phrase: $0, mark: mark) } }
            .sorted { $0.phrase.count > $1.phrase.count }
        for (phrase, mark) in ordered {
            let blocked = (mark.isNoun ? determiners : []).union(mark.proseAfter)
            // "1 Komma 2 Komma 3" can't be one decimal number: a chain of them is a list. Found as
            // character offsets before any change; matches are handled back to front, so the text
            // before each match (and its offset) is still the same.
            let chains = mark.betweenNumbers == .decimal ? numberChains(phrase, in: result) : []
            for range in commandMatches([phrase], in: result, blockedAfter: blocked,
                                        adjectives: mark.adjectives, determiners: determiners).reversed() {
                let atEnd = range.upperBound == result.endIndex
                if mark.onlyAtEnd && !atEnd { continue }
                let after = result[range.upperBound...]
                if isNumber(result[..<range.lowerBound].split(whereSeparator: \.isWhitespace).last),
                   isNumber(after.split(whereSeparator: \.isWhitespace).first?.trimmingSuffix(".,;:!?")) {
                    let offset = result.distance(from: result.startIndex, to: range.lowerBound)
                    let inList = chains.contains { $0.contains(offset) }
                    switch inList ? .mark : mark.betweenNumbers {
                    case .decimal:   // "3 Komma 5" → "3,5"
                        result = String(result[..<range.lowerBound]) + mark.mark + after
                        continue
                    case .unknown where ",.".contains(mark.mark):   // decimal or mark: keep the word
                        continue
                    case .mark, .unknown:
                        break
                    }
                }
                var next = String(after)
                if ".?!".contains(mark.mark), let first = next.first, first.isLetter {
                    next = first.uppercased() + next.dropFirst()
                }
                result = String(result[..<range.lowerBound]) + mark.mark + (atEnd ? "" : " ") + next
            }
        }
        return result
    }

    /// Where three or more numbers are joined by `phrase` ("1 komma 2 komma 3"), as character offsets.
    private static func numberChains(_ phrase: String, in text: String) -> [Range<Int>] {
        let joiner = phrase.split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
            .joined(separator: "\\s+")
        // The separators `commandMatches` takes around a phrase: the recogniser's own commas too.
        let pattern = "(?i)(?<![\\w,.])\\d+(?:[\\s,]+\(joiner)[\\s,.;:!?]+\\d+){2,}"
        var chains: [Range<Int>] = []
        var searchStart = text.startIndex
        while let found = text.range(of: pattern, options: .regularExpression, range: searchStart..<text.endIndex) {
            chains.append(text.distance(from: text.startIndex, to: found.lowerBound)
                          ..< text.distance(from: text.startIndex, to: found.upperBound))
            searchStart = found.upperBound
        }
        return chains
    }

    private static func isNumber(_ word: Substring?) -> Bool {
        guard let word, !word.isEmpty else { return false }
        return word.allSatisfy(\.isNumber)
    }

    private static func replace(_ phrases: [String], in text: String, with replacement: String,
                                blockedAfter blocked: Set<String>) -> String {
        var result = text
        // Replace back to front so earlier ranges stay valid.
        for range in commandMatches(phrases, in: text, blockedAfter: blocked).reversed() {
            result.replaceSubrange(range, with: replacement)
        }
        return result
    }
}

private extension Substring {
    /// Drops trailing characters from `characters` ("14." → "14").
    func trimmingSuffix(_ characters: String) -> Substring {
        var end = endIndex
        while end > startIndex, characters.contains(self[index(before: end)]) { end = index(before: end) }
        return self[..<end]
    }
}
