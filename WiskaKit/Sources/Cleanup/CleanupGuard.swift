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
        // A question gets no new words at all: any is an answer ("…of France? Paris."). An indirect
        // one ("let me know if…") keeps the usual allowance but gets none after it.
        let asked = question(original, rules: rules)
        let allowed = asked == .none || asked == .indirect ? max(1, maxNewWordShare * Double(output.count)) : 0
        if Double(newWords) > allowed {
            return .reject("new words")
        }
        if asked == .indirect {
            let tokens = clauseTokens(cleaned)
            // Near words count here only where they stand in for a word: "yes" is near "is".
            let new = newWordIndices(tokens.map(\.word), known: inputSet, digitsAllowed: spokeNumbers,
                                     repaired: repaired)
            if answersIndirectQuestion(original, tokens: tokens, newWords: new, input: input, grammar: grammar,
                                       rules: rules) {
                return .reject("question answered")
            }
        }
        // An added "not" flips the meaning, so it never counts as an allowed new word; a dropped
        // one flips it just as much. A negation said twice ("I don't, I don't think", "I don't
        // know, I really don't know") may lose its repeat, and one taken back ("I can't, I mean
        // I can come") may go.
        // Both sides counted alike: a kept "no wait" ("no wait time") is a negation in each.
        let outputNegations = negationIndices(output, rules: rules, kept: output).count
        if outputNegations > negationIndices(input, rules: rules, kept: output).count {
            return .reject("negation added")
        }
        let inputTokens = clauseTokens(original).filter { !rules.fillerSounds.contains($0.word) }
        // On the words without stutters: a stutter's copy is no restart of a false start.
        let abandoned = abandonedNegations(withoutRepeats(inputTokens), output: Set(output), rules: rules)
        if outputNegations < requiredNegations(inputTokens, rules: rules, abandoned: abandoned, output: output) {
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

    enum Question { case none, indirect, ambiguous, clear }

    /// Whether the dictation asks something. `clear` (the output must keep a "?"): the recogniser
    /// wrote "?", or the dictation starts with a question word. `ambiguous` (no new words, and a
    /// rewrite without "?" must keep the question's shape): a question word after fillers or a
    /// lead-in ("so what is…", "okay, vad är…") or starting a later sentence, which may well be a
    /// statement ("…. When you arrive, call me."); "do", "can" and the like, which start
    /// statements too ("do the dishes"). `indirect` (the question word must stay and nothing new
    /// may follow its clause, but the usual new words are allowed): only an indirect question
    /// ("tell me what…", "let me know if…"), so often a statement ("sai che…", "kolla om koden")
    /// that it can't cost a whole dictation its cleanup. A question word with no asking phrase
    /// before it is prose ("jag var hemma", "penso che").
    static func question(_ original: String, rules: LanguageRules) -> Question {
        if original.contains("?") { return .clear }
        // Filler sounds ("um", "eh") don't count: "um is it raining" starts with its question.
        if let first = sentences(original, rules: rules).first?.first, rules.questionWords.contains(first) {
            return .clear
        }
        if !openers(original, rules: rules, contractionNeedsSubject: true).isEmpty { return .ambiguous }
        return indirectQuestion(original, rules: rules).isEmpty ? .none : .indirect
    }

    /// A question rewritten as a statement without "?": a sentence's yes/no question word ("can
    /// you…", "so is it…", "zijn de…") no longer starts a sentence ("It is open."), or an indirect
    /// question's word ("tell me what…", "check whether…") is gone. Keeping the question's word
    /// order without "?" ("So is it open.") is a punctuation miss, not an answer, and so is a
    /// sentence joined on with a comma ("Thanks, do you need anything?"). A question word like
    /// "when" may move ("When you arrive, call me." → "Call me when you arrive."): answering such
    /// a question takes new words, which an ambiguous question doesn't get. A contracted opener
    /// asks only before a subject ("isn't it…", not "doesn't matter"), but a kept one keeps any
    /// opener ("do not forget" → "Don't forget").
    /// Question words that are verbs too, and so also open a yes/no question: Swedish "var"
    /// ("where", "was": "Var det öppet").
    static let verbQuestionWords: Set<String> = ["var"]

    static func turnedIntoStatement(_ original: String, cleaned: String, rules: LanguageRules) -> Bool {
        let yesNo = { (text: String, clauses: Bool, needsSubject: Bool) in
            openers(text, rules: rules, clauses: clauses, contractionNeedsSubject: needsSubject)
                .filter { !rules.indirectQuestionWords.contains($0) || verbQuestionWords.contains($0) }
        }
        var kept = yesNo(cleaned, true, false)
        for opener in yesNo(original, false, true) {
            guard let index = kept.firstIndex(of: opener) else { return true }
            kept.remove(at: index)
        }
        let output = Set(words(cleaned))
        return indirectQuestion(original, rules: rules).contains { !output.contains($0) }
    }

    /// The question words of indirect questions: those within a few words after an asking
    /// phrase ("tell me what…", "berätta vad…", "ich frage mich, ob…").
    static func indirectQuestion(_ text: String, rules: LanguageRules) -> [String] {
        let words = words(text).filter { !rules.fillerSounds.contains($0) }
        var found: [String] = []
        // Within one language: its asking phrases with its own question words.
        for language in rules.indirectQuestions {
            for phrase in language.leadIns where phrase.count <= words.count {
                for start in 0...(words.count - phrase.count) where Array(words[start..<start + phrase.count]) == phrase {
                    let end = start + phrase.count
                    let window = words[end..<min(words.count, end + indirectQuestionReach)]
                    if let word = window.first(where: language.words.contains) {
                        found.append(word)
                    }
                }
            }
        }
        return found
    }

    /// How many words after an asking phrase its question word may come ("tell me please what").
    static let indirectQuestionReach = 3

    /// Words a rewrite may put before an asking phrase ("Please let me know…").
    static let politeWords: Set<String> = [
        "please", "kindly", "just", "snälla", "vänligen", "bara", "bitte", "mal", "doch", "s'il", "vous", "plaît",
        "por", "favor", "per", "piacere", "alsjeblieft", "alstublieft", "even", "venligst", "lige", "gerne",
    ]

    /// Whether the cleaned text answers an indirect question: a new word anywhere (an answer can
    /// also come before the question: "The server is up; please check whether…") that is neither put into a clause between two words
    /// said next to each other or one apart ("…if the shop is really open", "I bought extra milk"
    /// for "I buyed extra milk") nor, with grammar, a fix of the word said after the one before it
    /// ("…if he goes" for "if he go"). An answer goes at the clause's end ("Tell me what the
    /// capital is Paris") or after a break ("…is open, yes it is").
    static func answersIndirectQuestion(_ original: String, tokens: [Token], newWords: [Int], input: [String],
                                        grammar: Bool, rules: LanguageRules) -> Bool {
        let new = Set(newWords)
        // Runs of new words: "going to" for "gonna" is one, standing in for one word said.
        var runs: [ClosedRange<Int>] = []
        for index in newWords.sorted() {
            if let last = runs.last, last.upperBound + 1 == index {
                runs[runs.count - 1] = last.lowerBound...index
            } else {
                runs.append(index...index)
            }
        }
        let spoken = clauseTokens(original)
        // In the asking clause, before its phrase ("Please let me know if…"): politeness, not an answer.
        let words = tokens.map(\.word)
        let polite: [Range<Int>] = rules.indirectQuestions.flatMap(\.leadIns).flatMap { phrase in
            phrase.count > words.count ? [] : (0...(words.count - phrase.count))
                .filter { Array(words[$0..<$0 + phrase.count]) == phrase }
                .map { start in ((tokens[..<start].lastIndex(where: \.breakAfter) ?? -1) + 1)..<start }
        }
        return runs.contains { run in
            if polite.contains(where: { $0.contains(run.lowerBound) && $0.contains(run.upperBound) }),
               run.allSatisfy({ politeWords.contains(words[$0]) }) {
                return false
            }
            let before = run.lowerBound - 1, after = run.upperBound + 1
            if before < 0 || tokens[before].breakAfter {
                // At a clause's start: a fix of its first words ("She and I" for "me and her") is
                // followed by a word said a word or two into a clause; an answer isn't.
                guard after < tokens.count, !new.contains(after), !run.contains(where: { tokens[$0].breakAfter }),
                      grammar else { return true }
                let right = tokens[after].word
                return !spoken.indices.contains { index in
                    let start = (spoken[..<index].lastIndex(where: \.breakAfter) ?? -1) + 1
                    return spoken[index].word == right && (1...run.count + 1).contains(index - start)
                }
            }
            guard !new.contains(before) else { return true }
            // The nearest word to the left that was said ("want" in "want to" for "wanna" isn't).
            var said = before
            while said > 0, !input.contains(tokens[said].word), !tokens[said - 1].breakAfter, !new.contains(said - 1) {
                said -= 1
            }
            let left = tokens[said].word
            let gap = before - said   // words between it and the run that stand in for said ones
            // Only places inside the input: past its end, nothing was said there.
            let saidAfterLeft = input.indices.filter { input[$0] == left }.map { $0 + 1 + gap }
                .filter { $0 < input.count }
            if grammar, run.count == 1,
               saidAfterLeft.contains(where: { input.indices.contains($0) && isNear(input[$0], tokens[run.lowerBound].word) }) {
                return false
            }
            guard after < tokens.count, !run.contains(where: { tokens[$0].breakAfter }) else { return true }
            let right = tokens[after].word
            // Put into the clause: its neighbours were said next to each other, or with a word
            // or two between them that it replaces.
            return !saidAfterLeft.contains { input[$0..<min(input.count, $0 + 2)].contains(right) }
        }
    }

    struct Token: Equatable {
        var word: String
        /// A clause ends after the word: at a comma, a dash, a colon or a sentence's end.
        var breakAfter = false
        /// A sentence ends after the word: ".", "?", "!", ";", ":", "…" or a new line.
        var sentenceEnd = false
    }

    /// The text's words, each marked if a clause or a sentence ends after it.
    static func clauseTokens(_ text: String) -> [Token] {
        var tokens: [Token] = []
        var word = String.UnicodeScalarView()
        var afterSpace = true
        for scalar in text.lowercased().unicodeScalars {
            if CharacterSet.alphanumerics.contains(scalar) {
                word.append(scalar)
                afterSpace = false
                continue
            }
            if !word.isEmpty {
                tokens.append(Token(word: String(word)))
                word.removeAll()
            }
            // A hyphen breaks only after a space ("I don't - I think"), not in "T-shirt".
            if !tokens.isEmpty, clauseBreaks.contains(scalar) || (scalar == "-" && afterSpace) {
                tokens[tokens.count - 1].breakAfter = true
                if sentenceBreaks.contains(scalar) { tokens[tokens.count - 1].sentenceEnd = true }
            }
            afterSpace = CharacterSet.whitespacesAndNewlines.contains(scalar)
        }
        if !word.isEmpty { tokens.append(Token(word: String(word))) }
        return tokens
    }

    static let clauseBreaks = CharacterSet(charactersIn: ",;:.!?…—–\n")
    static let sentenceBreaks = CharacterSet(charactersIn: ";:.!?…\n")

    /// Each sentence's question word, if it starts one after fillers and lead-ins ("so is…"),
    /// contracted or not ("don't" is "do", "isn't" is "is"); with `clauses`, each clause's too,
    /// after a comma or a dash. With `contractionNeedsSubject`, a contracted one counts only
    /// before a subject pronoun ("isn't it…", "don't you…"), not in a statement ("doesn't matter").
    static func openers(_ text: String, rules: LanguageRules, clauses: Bool = false,
                        contractionNeedsSubject: Bool = false) -> [String] {
        let questionWords = rules.questionWords.union(rules.ambiguousQuestionWords)
        return sentences(text, rules: rules, separators: clauses ? ".!?;:\n,—–" : ".!?;:\n").compactMap { sentence in
            guard let index = sentence.firstIndex(where: { !rules.softFillers.contains($0) && !rules.leadIns.contains($0) })
            else { return nil }
            let first = sentence[index]
            // "don't" and "can't" split into a stem and "t"; "dont" and "cannot" are one word.
            let split = sentence.indices.contains(index + 1) && sentence[index + 1] == "t"
            if let contracted = contractedOpeners[first] ?? (split ? first : nil) {
                let next = split ? index + 2 : index + 1
                let asks = sentence.indices.contains(next) && rules.subjectPronouns.contains(sentence[next])
                guard asks || !contractionNeedsSubject else { return nil }
                return questionWords.contains(contracted) ? contracted : nil
            }
            return questionWords.contains(first) ? first : nil
        }
    }

    /// English contractions' stems ("don't" → "don", "t") as the question word they contract.
    static let contractedOpeners: [String: String] = [
        "don": "do", "dont": "do", "doesn": "does", "doesnt": "does", "isn": "is", "isnt": "is",
        "aren": "are", "arent": "are", "couldn": "could", "couldnt": "could", "cannot": "can", "cant": "can",
    ]

    /// The text's sentences as words, without filler sounds.
    static func sentences(_ text: String, rules: LanguageRules, separators: String = ".!?;:\n") -> [[String]] {
        text.split(whereSeparator: { separators.contains($0) })
            .map { words(String($0)).filter { !rules.fillerSounds.contains($0) } }
            .filter { !$0.isEmpty }
    }

    /// Negations, leaving out a self-correction's "no" ("no wait") and the "t" of "T-shirt":
    /// "t" negates only after a contraction's stem ("can't", "don't").
    static func negationCount(_ words: [String], rules: LanguageRules) -> Int {
        negationIndices(words, rules: rules).count
    }

    /// `kept`: the rewrite's words. A self-correction ("no wait") is cleaned away whole; when its
    /// last word stays next to the word said after it ("there's no wait time" → "…a wait time"),
    /// its "no" was a negation.
    static func negationIndices(_ words: [String], rules: LanguageRules, kept: [String]? = nil) -> [Int] {
        var skipped = Set<Int>()
        for phrase in rules.selfCorrections where phrase.count <= words.count {
            for start in 0...(words.count - phrase.count) where Array(words[start..<start + phrase.count]) == phrase {
                let next = start + phrase.count
                if let kept, let last = phrase.last, next < words.count,
                   zip(kept, kept.dropFirst()).contains(where: { $0 == last && $1 == words[next] }) {
                    continue
                }
                skipped.insert(start)
            }
        }
        return words.indices.filter { index in
            let word = words[index]
            guard rules.negationWords.contains(word), !skipped.contains(index) else { return false }
            return word != "t" || (index > 0 && contractionStems.contains(words[index - 1]))
        }
    }

    static let contractionStems: Set<String> = [
        "can", "don", "won", "isn", "aren", "wasn", "weren", "didn", "doesn", "hasn", "haven", "hadn",
        "shouldn", "wouldn", "couldn", "mustn", "mightn", "needn", "shan", "ain",
    ]

    /// How many negations a faithful rewrite keeps: one per negation, from its negated word to
    /// its clause's end ("is not a bug", "is not a feature"), a phrase said again word for word
    /// ("I don't know, I really don't know") once. Left out: a stutter ("I don't, I don't
    /// think"), a bare "no" between commas that corrects ("Tuesday, no, Wednesday"), and a
    /// negation taken back by a correction right after it that says its word again ("I can't, I
    /// mean I can come"); one whose word isn't said again stays ("I don't want to go, I mean
    /// it"). Neither do negations in an `abandoned` false start (see `abandonedNegations`), up to
    /// its count.
    static func requiredNegations(_ input: [Token], rules: LanguageRules, abandoned: [String: Int] = [:],
                                  output: [String] = []) -> Int {
        let tokens = withoutRepeats(input)
        let words = tokens.map(\.word)
        let corrections = correctionMarkerStarts(words, rules: rules)
        var abandoned = abandoned
        var negated: [[String]: (times: Int, word: String)] = [:]
        for index in negationIndices(words, rules: rules, kept: output) where !isBareCorrection(tokens, at: index) {
            let word = words[index]
            let attached = attachedWord(words, at: index, rules: rules)
            if let left = abandoned[word + " " + attached], left > 0 {
                abandoned[word + " " + attached] = left - 1
                continue
            }
            let retracted = corrections.contains { start, length in
                start > index && start - index <= retractionReach
                    && words[(start + length)..<min(words.count, start + length + correctionReach)].contains(attached)
            }
            guard !retracted else { continue }
            let start = max(0, min(index, attachedIndex(words, at: index, rules: rules)))
            let end = tokens[index...].firstIndex(where: \.breakAfter) ?? tokens.count - 1
            // Its last word tells whether the rewrite kept the copy ("know" in "don't know").
            let phrase = Array(words[start...end])
            negated[phrase, default: (0, phrase.last ?? attached)].times += 1
        }
        // A phrase said again counts once, unless the rewrite keeps its word as often: then each
        // copy keeps its "not" ("I don't know. I really don't know." → "… I really know." flips one).
        return negated.values.reduce(0) { count, phrase in
            count + max(1, min(phrase.times, output.filter { $0 == phrase.word }.count))
        }
    }

    /// A negation word that, standing alone between commas, corrects what came before.
    static let bareNo: Set<String> = ["no", "não", "non", "nej", "nein", "nee"]

    /// A negation that is a clause of its own between commas or dashes, with more after it: a
    /// correction ("Tuesday, no, Wednesday"), not an answer after a question ("tea? No, thanks").
    static func isBareCorrection(_ tokens: [Token], at index: Int) -> Bool {
        bareNo.contains(tokens[index].word) && index > 0 && index + 1 < tokens.count
            && tokens[index - 1].breakAfter && !tokens[index - 1].sentenceEnd
            && tokens[index].breakAfter && !tokens[index].sentenceEnd
    }

    /// Where the word a negation negates is: before "not"/"inte"/"nicht" and a contraction's "t"
    /// ("can't"), after "never"/"no"/"non".
    static func attachedIndex(_ words: [String], at index: Int, rules: LanguageRules) -> Int {
        rules.postverbalNegations.contains(words[index]) || words[index] == "t" ? index - 1 : index + 1
    }

    static func attachedWord(_ words: [String], at index: Int, rules: LanguageRules) -> String {
        let attachedIndex = attachedIndex(words, at: index, rules: rules)
        return words.indices.contains(attachedIndex) ? words[attachedIndex] : ""
    }

    /// Negations in false starts: the clause breaks off within a word of the negation, the
    /// rewrite drops both what it negated and the words up to the break, and a new clause follows
    /// ("I don't, I think…", "jag vill inte, jag tror…"), so the clause is gone, not flipped
    /// ("That is not true, I promise" keeps "is"). The new clause starts with a subject, or in a
    /// language that leaves the subject out, after the negated verb ("no quiero, creo…"); one
    /// that is only a short aside ("I do not, honestly, want to go", "I don't, I think, want…")
    /// goes on with the negated clause. Soft fillers after the break are skipped ("I don't, like,
    /// I…"). The negated word may stay when the new clause says the same negation of it again
    /// ("I don't, I really don't know"). Counted by negation and negated word.
    static func abandonedNegations(_ tokens: [Token], output: Set<String>, rules: LanguageRules) -> [String: Int] {
        let words = tokens.map(\.word)
        var abandoned: [String: Int] = [:]
        for index in negationIndices(words, rules: rules) {
            let reach = index...min(index + abandonedReach, tokens.count - 1)
            guard let end = reach.first(where: { tokens[$0].breakAfter }), end + 1 < tokens.count else { continue }
            let attachedIndex = attachedIndex(words, at: index, rules: rules)
            let attached = words.indices.contains(attachedIndex) ? words[attachedIndex] : ""
            let next = words[(end + 1)...].firstIndex { !rules.softFillers.contains($0) } ?? end + 1
            let restated = negationIndices(words, rules: rules).contains { later in
                later > next && words[later] == words[index] && attachedWord(words, at: later, rules: rules) == attached
            }
            // A false start is restarted: the new clause says the negated word again ("I can't, I can
            // come"). One that just carries on ("we won't, we promise") keeps its negation required.
            guard restated || words[(end + 1)...].contains(attached) else { continue }
            let gone = (restated ? [] : [attached]) + words[(index + 1)..<(end + 1)]
            guard gone.allSatisfy({ !output.contains($0) }) else { continue }
            let verbSaid = attachedIndex > index && attachedIndex <= end
            guard rules.subjectPronouns.contains(words[next]) || verbSaid else { continue }
            let aside = next..<min(next + asideLength, tokens.count - 1)
            guard !aside.contains(where: { tokens[$0].breakAfter }) else { continue }
            abandoned[words[index] + " " + attached, default: 0] += 1
        }
        return abandoned
    }

    /// How many words after a negation its abandoned clause may break off ("I don't know, I…").
    static let abandonedReach = 1
    /// The most words an aside between two breaks has ("honestly", "you know", "to be honest").
    static let asideLength = 3

    /// Where each correction ("I mean", "jag menar") starts, and its length in words.
    static func correctionMarkerStarts(_ words: [String], rules: LanguageRules) -> [(start: Int, length: Int)] {
        rules.correctionMarkers.filter { $0.count <= words.count }.flatMap { marker in
            (0...(words.count - marker.count))
                .filter { Array(words[$0..<$0 + marker.count]) == marker }
                .map { (start: $0, length: marker.count) }
        }
    }

    /// A correction takes back only a negation at most this many words before it, a false start
    /// ("I can't, I mean…", "non posso, cioè…"), not a whole clause ("I never liked it, I mean…").
    static let retractionReach = 2
    /// How far after a correction its restated word may come, in words.
    static let correctionReach = 5

    /// The words with stutters removed: a run said twice in a row ("i don t i don t") once.
    static func withoutRepeats(_ words: [Token]) -> [Token] {
        var words = words
        var index = 0
        while index < words.count {
            // A stutter breaks off: its second copy goes on in the same clause ("I don't, I don't
            // think"). A whole clause said again ("I don't know. I don't know.") is no stutter.
            let repeated = (1...4).first { length in
                index + 2 * length < words.count && !words[index + 2 * length - 1].breakAfter
                    && words[index..<index + length].map(\.word) == words[index + length..<index + 2 * length].map(\.word)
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
        newWordIndices(output, known: known, digitsAllowed: digitsAllowed, nearWords: nearWords, repaired: repaired).count
    }

    /// Where `newWordCount`'s new words are.
    static func newWordIndices(_ output: [String], known: Set<String>, digitsAllowed: Bool,
                               nearWords: [String] = [], repaired: Set<String> = []) -> [Int] {
        var new: [Int] = []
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
                new.append(index)
                index += 1
            }
        }
        return new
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
