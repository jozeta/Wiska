import Core
import Foundation

/// Decides whether a model rewrite is faithful enough to paste.
public enum CleanupGuard {
    public enum Verdict: Equatable {
        case accept
        case reject(String)
    }

    static let maxNewWordShare = 0.2

    public static func check(original: String, cleaned: String, level: CleanupLevel,
                             rules: LanguageRules = .default, grammar: Bool = false,
                             terms: Bool = false, isKnownWord: (String) -> Bool = { _ in false }) -> Verdict {
        let output = words(cleaned)
        guard !output.isEmpty else { return .reject("empty") }

        let input = words(original).filter { !rules.fillerSounds.contains($0) }
        let inputSet = Set(input)
        // Swedish IT terms the model wrote in place of misheard words ("Gira" → "Jira").
        let repaired = terms ? termRepairs(input, output: output, isKnownWord: isKnownWord) : []
        let spokeNumbers = input.contains { rules.numberWords.contains($0) || isNumeric($0) }
        // Grammar fixes change words ("buyed" → "bought"): a word near one that was said isn't new.
        let newWords = newWordCount(output, known: inputSet, digitsAllowed: spokeNumbers,
                                    nearWords: grammar ? input : [], repaired: repaired)
        // A question gets no new words at all: any is an answer ("…of France? Paris.").
        let asked = question(original, rules: rules)
        let allowed = asked == .none ? max(1, maxNewWordShare * Double(output.count)) : 0
        if Double(newWords) > allowed {
            return .reject("new words")
        }
        // An added "not" flips the meaning, so it never counts as an allowed new word; a dropped
        // one flips it just as much. A stuttered negation ("I don't, I don't think") may go.
        let outputNegations = negationCount(output, rules: rules)
        if outputNegations > negationCount(input, rules: rules) {
            return .reject("negation added")
        }
        if outputNegations < negationCount(withoutRepeats(input), rules: rules) {
            return .reject("negation dropped")
        }
        // A spoken question must stay a question; a statement in its place is an answer.
        if !cleaned.contains("?"), asked != .none {
            if asked == .clear || turnedIntoStatement(original, cleaned: cleaned, rules: rules) {
                return .reject("question answered")
            }
        }

        let required = requiredWords(input, rules: rules)
        guard !required.isEmpty else { return .accept }
        let outputSet = Set(output)
        let outputHasDigits = output.contains { isNumeric($0) }
        let joinedPairs = Set(zip(output, output.dropFirst()).map { $0 + $1 })
        let kept = required.filter { word in
            outputSet.contains(word) || joinedPairs.contains(word)   // "imorgon" → "i morgon"
                || (outputHasDigits && rules.numberWords.contains(word))   // "two thirty" → "2:30"
                || (grammar && output.contains { isNear(word, $0) })   // "go" fixed to "goes"
                || repaired.contains(word)
        }.count
        // Light must not remove any word besides fillers (with grammar: fix ~1 in 5);
        // Polished may drop false starts.
        let minimumKept = level == .light ? (grammar ? 0.8 : 1.0) : 0.4
        if Double(kept) / Double(required.count) < minimumKept { return .reject("dropped words") }
        return .accept
    }

    enum Question { case none, ambiguous, clear }

    /// Whether the dictation asks something. `clear` (the output must keep a "?"): the recogniser
    /// wrote "?", or the dictation starts with a question word. `ambiguous` (no new words, and a
    /// rewrite without "?" must keep the question's shape): a question word after fillers or a
    /// lead-in ("so what is…", "okay, vad är…") or starting a later sentence, which may well be a
    /// statement ("…. When you arrive, call me."); "do", "can" and the like, which start
    /// statements too ("do the dishes"); and a question word anywhere ("tell me what…").
    static func question(_ original: String, rules: LanguageRules) -> Question {
        if original.contains("?") { return .clear }
        // Filler sounds ("um", "eh") don't count: "um is it raining" starts with its question.
        if let first = sentences(original, rules: rules).first?.first, rules.questionWords.contains(first) {
            return .clear
        }
        if !openers(original, rules: rules).isEmpty
            || words(original).contains(where: rules.indirectQuestionWords.contains) {
            return .ambiguous
        }
        return .none
    }

    /// A question rewritten as a statement without "?": a sentence's question word ("can you…",
    /// "so is it…", "zijn de…") no longer starts a sentence ("It is open."), or a word that asks
    /// wherever it stands ("tell me what…", "whether") is gone. Keeping the question's word order
    /// without "?" ("So is it open.") is a punctuation miss, not an answer.
    static func turnedIntoStatement(_ original: String, cleaned: String, rules: LanguageRules) -> Bool {
        var kept = openers(cleaned, rules: rules)
        for opener in openers(original, rules: rules) {
            guard let index = kept.firstIndex(of: opener) else { return true }
            kept.remove(at: index)
        }
        let output = Set(words(cleaned))
        return words(original).contains { rules.indirectQuestionWords.contains($0) && !output.contains($0) }
    }

    /// Each sentence's question word, if it starts one after fillers and lead-ins ("so is…").
    static func openers(_ text: String, rules: LanguageRules) -> [String] {
        let questionWords = rules.questionWords.union(rules.ambiguousQuestionWords)
        return sentences(text, rules: rules).compactMap { sentence in
            sentence.first { !rules.softFillers.contains($0) && !rules.leadIns.contains($0) }
                .flatMap { questionWords.contains($0) ? $0 : nil }
        }
    }

    /// The text's sentences as words, without filler sounds.
    static func sentences(_ text: String, rules: LanguageRules) -> [[String]] {
        text.split(whereSeparator: { ".!?;:\n".contains($0) })
            .map { words(String($0)).filter { !rules.fillerSounds.contains($0) } }
            .filter { !$0.isEmpty }
    }

    /// Negations, leaving out a self-correction's "no" ("no wait") and the "t" of "T-shirt":
    /// "t" negates only after a contraction's stem ("can't", "don't").
    static func negationCount(_ words: [String], rules: LanguageRules) -> Int {
        var skipped = Set<Int>()
        for phrase in rules.selfCorrections where phrase.count <= words.count {
            for start in 0...(words.count - phrase.count) where Array(words[start..<start + phrase.count]) == phrase {
                skipped.insert(start)
            }
        }
        return words.indices.filter { index in
            let word = words[index]
            guard rules.negationWords.contains(word), !skipped.contains(index) else { return false }
            return word != "t" || (index > 0 && contractionStems.contains(words[index - 1]))
        }.count
    }

    static let contractionStems: Set<String> = [
        "can", "don", "won", "isn", "aren", "wasn", "weren", "didn", "doesn", "hasn", "haven", "hadn",
        "shouldn", "wouldn", "couldn", "mustn", "mightn", "needn", "shan", "ain",
    ]

    /// The words with stutters removed: a run said twice in a row ("i don t i don t") once.
    static func withoutRepeats(_ words: [String]) -> [String] {
        var words = words
        var index = 0
        while index < words.count {
            let repeated = (1...4).first { length in
                index + 2 * length <= words.count
                    && words[index..<index + length] == words[index + length..<index + 2 * length]
            }
            if let repeated {
                words.removeSubrange(index..<index + repeated)
            } else {
                index += 1
            }
        }
        return words
    }

    /// Words a grammar fix turns into each other: "a"/"an", "has"/"have", "buyed"/"bought".
    static func isNear(_ a: String, _ b: String) -> Bool {
        // Two short words are near only with one letter changed ("to"/"too"; not "on"/"me"),
        // but a short word may grow into a longer form ("do"/"does", "go"/"goes").
        let limit = max(a.count, b.count) <= 2 ? 1 : max(2, max(a.count, b.count) / 2)
        return PhraseMatcher.editDistance(a, b, limit: limit) <= limit
    }

    /// Misheard input words the output repaired: gone from the output, and either inside a term
    /// word ("elastic" in "elasticsearch") or, when not a real word, near a word the model wrote
    /// ("posgres"/"postgres", "kubenetesklustret"/"kubernetes" + "klustret"), listed term or not.
    /// A real word is what was said unless it's one letter off a listed term ("gira"/"jira") or
    /// starts with one ("puller"/"pull"), so "ploga" never becomes "deploya".
    static func termRepairs(_ input: [String], output: [String], isKnownWord: (String) -> Bool) -> Set<String> {
        let inputSet = Set(input)
        let termWords = output.filter(TechTerms.isTermWord)
        let written = output.filter { !inputSet.contains($0) }
        let writtenPairs = zip(output, output.dropFirst()).filter { !inputSet.contains($0.0) }.map { $0.0 + $0.1 }
        return Set(input.filter { word in
            guard !Set(output).contains(word) else { return false }
            if termWords.contains(where: { $0.count > word.count && $0.contains(word) }) { return true }
            guard isKnownWord(word) else { return (written + writtenPairs).contains { isNear(word, $0) } }
            return termWords.contains { term in
                PhraseMatcher.editDistance(word, term, limit: 1) <= 1 || (term.count >= 4 && word.hasPrefix(term))
            }
        })
    }

    /// Input words that must survive cleanup: everything but fillers and filler phrases.
    static func requiredWords(_ input: [String], rules: LanguageRules = .default) -> [String] {
        var droppable = Set<Int>()
        for phrase in rules.fillerPhrases where phrase.count <= input.count {
            for start in 0...(input.count - phrase.count) where Array(input[start..<start + phrase.count]) == phrase {
                droppable.formUnion(start..<start + phrase.count)
            }
        }
        return input.enumerated()
            .filter { !droppable.contains($0.offset) && !rules.softFillers.contains($0.element) }
            .map(\.element)
    }

    /// Output words not present in the input. Not counted as new (review I4): words that only
    /// differ in spacing ("imorgon" → "i morgon") and — only if a number was spoken — digits
    /// ("two thirty" → "2:30"). Digits out of nowhere are how answers look ("3:15 pm").
    static func newWordCount(_ output: [String], known: Set<String>, digitsAllowed: Bool,
                             nearWords: [String] = [], repaired: Set<String> = []) -> Int {
        var count = 0
        // Repairs stand in for misheard words, one for each; more would be added content.
        var allowance = repaired.count
        var index = 0
        while index < output.count {
            let word = output[index]
            if known.contains(word) || (digitsAllowed && isNumeric(word))
                || nearWords.contains(where: { isNear(word, $0) }) {
                index += 1
            } else if allowance > 0, TechTerms.isTermWord(word) || repaired.contains(where: { isNear($0, word) }) {
                allowance -= 1
                index += 1
            } else if index + 1 < output.count, known.contains(word + output[index + 1]) {
                index += 2
            } else {
                count += 1
                index += 1
            }
        }
        return count
    }

    /// "5", "30", and ordinal digits like "5th", "1st", "3rd".
    static func isNumeric(_ word: String) -> Bool {
        let digits = word.prefix { $0.isNumber }
        return !digits.isEmpty && word.count - digits.count <= 2
            && word.dropFirst(digits.count).allSatisfy(\.isLetter)
    }

    static func words(_ text: String) -> [String] {
        text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }
}
