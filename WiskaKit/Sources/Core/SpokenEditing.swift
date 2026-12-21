/// A punctuation mark said aloud: "question mark" → "?".
public struct SpokenMark: Sendable, Equatable {
    /// What the mark means between two numbers ("3 Komma 5", "1 comma 2").
    public enum BetweenNumbers: Sendable, Equatable {
        /// The language's decimal separator: "3 Komma 5" → "3,5".
        case decimal
        /// An ordinary mark, even there: English "1 comma 2" → "1, 2".
        case mark
        /// The language is unknown (merged rules): a comma or full stop between numbers may be
        /// either, so the word stays.
        case unknown
    }

    public let phrases: [String]
    public let mark: String
    /// Words that are often ordinary prose ("trial period", "à ce point") count as the mark
    /// only as the dictation's last words.
    public let onlyAtEnd: Bool
    /// Also an ordinary noun ("the colon", "en punkt"): after a determiner it stays a word.
    public let isNoun: Bool
    /// Words that make the noun part of a noun phrase even without a determiner, so a final
    /// "grace period" or "nästa punkt" stays prose. Only words that don't end a sentence
    /// themselves: after anything else a mark still converts.
    public let proseAfter: Set<String>
    /// Adjectives that make a noun phrase only after a determiner ("a long period", "en viktig
    /// punkt"); alone they may end the sentence ("C'est bon point" → "C'est bon.").
    public let adjectives: Set<String>
    /// Set per language; marks rebuilt for merged rules fall back to `.unknown`.
    public let betweenNumbers: BetweenNumbers

    public init(_ phrases: [String], _ mark: String, onlyAtEnd: Bool = false, isNoun: Bool = false,
                proseAfter: Set<String> = [], adjectives: Set<String> = [], betweenNumbers: BetweenNumbers = .unknown) {
        self.phrases = phrases
        self.mark = mark
        self.onlyAtEnd = onlyAtEnd
        self.isNoun = isNoun
        self.proseAfter = proseAfter
        self.adjectives = adjectives
        self.betweenNumbers = betweenNumbers
    }
}

/// Words whose final dot doesn't end a sentence ("Dr. Smith", "t.ex. äpplen"), so "delete last
/// sentence" doesn't stop inside one. All entries are lower-case and end in a dot.
public struct Abbreviations: Sendable, Equatable {
    /// Always an abbreviation.
    public var words: Set<String>
    /// An abbreviation only before a name: a capitalised word that isn't one of `sentenceOpeners`
    /// (French "M. Dupont"; "le film M. Il est long." ends after "M.").
    public var titles: Set<String>
    /// Lower-case words that start sentences rather than names, read up to an apostrophe ("c'est" → "c").
    public var sentenceOpeners: Set<String>
    /// Short words of this language that often end a sentence and look like another language's
    /// abbreviation without its dot (German and Spanish "es": "Ich mache es.", "Así es.").
    public var endingWords: Set<String>

    public init(words: Set<String> = [], titles: Set<String> = [], sentenceOpeners: Set<String> = [],
                endingWords: Set<String> = []) {
        self.words = words
        self.titles = titles
        self.sentenceOpeners = sentenceOpeners
        self.endingWords = endingWords
    }

    /// Whether `word` (with its dot, any case) followed by `next` is an abbreviation, not a sentence end.
    public func contains(_ word: String, before next: Substring) -> Bool {
        let word = word.lowercased()
        if words.contains(word) { return true }
        guard titles.contains(word), let first = next.first, first.isUppercase else { return false }
        let opener = next.prefix { $0.isLetter }.lowercased()
        return !sentenceOpeners.contains(opener)
    }

    /// Every language's abbreviations, minus those that are an ordinary or sentence-ending word in
    /// one of them (Italian "es." is Spanish and German "es", which end sentences: "Así es.").
    static func merged(_ all: [Abbreviations], ordinaryWords: Set<String>) -> Abbreviations {
        var merged = all.reduce(into: Abbreviations()) { merged, next in
            merged.words.formUnion(next.words)
            merged.titles.formUnion(next.titles)
            merged.sentenceOpeners.formUnion(next.sentenceOpeners)
            merged.endingWords.formUnion(next.endingWords)
        }
        let words = ordinaryWords.union(merged.endingWords)
        let isWord = { (abbreviation: String) in words.contains(String(abbreviation.dropLast())) }
        merged.words = merged.words.filter { !isWord($0) }
        merged.titles = merged.titles.filter { !isWord($0) }
        return merged
    }
}

extension Language {
    /// Punctuation said aloud. Words that are mostly something else ("komma", Swedish for "come")
    /// are left out. Between numbers, the comma is a decimal in every language but English, and
    /// a full stop is a mark, except words that are also read out as a dot (Swedish "punkt",
    /// Danish "punktum": "version 2 punkt 1"), which stay words there.
    var spokenMarks: [SpokenMark] {
        switch self {
        case .english: [
            SpokenMark(["comma"], ",", betweenNumbers: .mark), SpokenMark(["full stop"], ".", betweenNumbers: .mark), SpokenMark(["period"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "grace", "trial", "billing", "notice", "waiting", "cooling", "probation", "probationary",
                "transition", "transitional", "reporting", "payment", "accounting", "fiscal", "tax",
                "study", "warranty", "contract", "holding", "lockup", "whole", "entire", "initial"], adjectives: [
                "time", "same", "first", "third", "last", "next", "previous", "short", "long", "given"], betweenNumbers: .mark),
            SpokenMark(["question mark"], "?"), SpokenMark(["exclamation mark", "exclamation point"], "!"),
            SpokenMark(["colon"], ":", isNoun: true), SpokenMark(["semicolon", "semi colon"], ";")]
        case .swedish: [
            SpokenMark(["kommatecken"], ",", betweenNumbers: .decimal), SpokenMark(["punkt"], ".", isNoun: true, proseAfter: [
                "nästa", "sista", "första", "samma", "varje", "enda"], adjectives: [
                "andra", "tredje", "viktig", "viktiga", "viktigaste", "svag", "svaga", "stark", "starka",
                "övrig", "övriga", "ny", "nya"]),   // between numbers a dot ("version 2 punkt 1"): stays a word
            SpokenMark(["frågetecken"], "?"),
            SpokenMark(["utropstecken"], "!"), SpokenMark(["kolon"], ":"), SpokenMark(["semikolon"], ";")]
        case .german: [
            SpokenMark(["komma"], ",", betweenNumbers: .decimal), SpokenMark(["punkt"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "nächster", "nächsten", "nächste", "springende", "springenden", "gleichen", "selben", "jeden",
                "jeder"], adjectives: [
                "letzter", "letzten", "letzte", "erster", "ersten", "erste", "wichtiger", "wichtigen", "wichtige",
                "schwacher", "schwachen", "toter", "toten"], betweenNumbers: .mark),
            SpokenMark(["fragezeichen"], "?"),
            SpokenMark(["ausrufezeichen"], "!"), SpokenMark(["doppelpunkt"], ":"), SpokenMark(["semikolon"], ";")]
        case .french: [
            SpokenMark(["virgule"], ",", betweenNumbers: .decimal), SpokenMark(["point final"], ".", betweenNumbers: .mark), SpokenMark(["point"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "prochain", "chaque", "quel"], adjectives: [
                "bon", "mauvais", "dernier", "premier", "seul", "même", "autre", "petit", "gros", "grand", "fort",
                "faible"], betweenNumbers: .mark),
            SpokenMark(["point d'interrogation"], "?"), SpokenMark(["point d'exclamation"], "!"),
            SpokenMark(["deux-points", "deux points"], ":"), SpokenMark(["point-virgule", "point virgule"], ";")]
        case .spanish: [
            SpokenMark(["coma"], ",", betweenNumbers: .decimal),
            SpokenMark(["punto final", "punto y seguido"], ".", betweenNumbers: .mark),
            SpokenMark(["signo de interrogación"], "?"), SpokenMark(["signo de exclamación"], "!"),
            SpokenMark(["dos puntos"], ":"), SpokenMark(["punto y coma"], ";")]
        case .italian: [
            SpokenMark(["virgola"], ",", betweenNumbers: .decimal), SpokenMark(["punto fermo"], ".", betweenNumbers: .mark), SpokenMark(["punto interrogativo"], "?"),
            SpokenMark(["punto esclamativo"], "!"), SpokenMark(["due punti"], ":"), SpokenMark(["punto e virgola"], ";")]
        case .portuguese: [
            SpokenMark(["vírgula"], ",", betweenNumbers: .decimal), SpokenMark(["ponto final"], ".", betweenNumbers: .mark), SpokenMark(["ponto de interrogação"], "?"),
            SpokenMark(["ponto de exclamação"], "!"), SpokenMark(["dois pontos"], ":"), SpokenMark(["ponto e vírgula"], ";")]
        case .danish: [
            SpokenMark(["komma"], ",", betweenNumbers: .decimal), SpokenMark(["punktum"], ".")   /* also the dot in versions, addresses */, SpokenMark(["spørgsmålstegn"], "?"),
            SpokenMark(["udråbstegn"], "!"), SpokenMark(["kolon"], ":"), SpokenMark(["semikolon"], ";")]
        case .dutch: [
            SpokenMark(["komma"], ",", betweenNumbers: .decimal), SpokenMark(["punt"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "volgend", "volgende", "elk", "ieder", "zelfde"], adjectives: [
                "belangrijk", "belangrijke", "laatste", "eerste", "zwak", "zwakke", "sterk", "sterke", "goed",
                "goede", "nieuw", "nieuwe", "dood", "dode"], betweenNumbers: .mark),
            SpokenMark(["vraagteken"], "?"),
            SpokenMark(["uitroepteken"], "!"), SpokenMark(["dubbele punt"], ":"), SpokenMark(["puntkomma"], ";")]
        }
    }

    /// Removes the sentence said just before it.
    var deleteSentencePhrases: [String] {
        switch self {
        case .english: ["delete last sentence", "undo that"]
        case .swedish: ["radera sista meningen", "ångra det"]
        case .german: ["letzten satz löschen", "mach das rückgängig"]
        case .french: ["supprime la dernière phrase", "annule ça"]
        case .spanish: ["borra la última frase", "deshaz eso"]
        case .italian: ["cancella l'ultima frase", "annulla quello"]
        case .portuguese: ["apaga a última frase", "desfaz isso"]
        case .danish: ["slet sidste sætning", "fortryd det"]
        case .dutch: ["verwijder laatste zin", "maak dat ongedaan"]
        }
    }

    /// Names, titles and Latin abbreviations travel between languages ("Dr. Smith" in Swedish
    /// text), so every language knows the common ones; the few that are ordinary words elsewhere
    /// belong only to their own language. Ones that often end a sentence ("etc.", "m.m.", "ecc.")
    /// are left out on purpose.
    var abbreviations: Abbreviations {
        let common: Set<String> = [
            "dr.", "mr.", "mrs.", "ms.", "st.", "e.g.", "i.e.", "vs.", "prof.",   // English
            "bl.a.", "t.ex.", "d.v.s.", "dvs.", "s.k.", "resp.",                  // Swedish
            "z.b.", "hr.", "fr.", "bzw.", "d.h.", "u.a.", "ca.",                  // German
            "mme.", "mlle.", "cf.",                                               // French
            "sr.", "sra.", "srta.", "dra.", "ud.", "p.ej.",                       // Spanish
            "sig.", "dott.",                                                      // Italian
            "srs.", "exa.", "p.ex.",                                              // Portuguese
            "f.eks.", "hhv.", "evt.",                                             // Danish
            "dhr.", "mevr.", "bijv.", "o.a.", "d.w.z.",                           // Dutch
        ]
        switch self {
        case .italian:   // "ad es." (ad esempio); Spanish "es" ends sentences, so it is Italian only
            return Abbreviations(words: common.union(["es."]))
        case .french:    // "M. Dupont"; a single letter can also end a sentence ("le film M.")
            return Abbreviations(words: common, titles: ["m."], sentenceOpeners: [
                "il", "ils", "elle", "elles", "on", "je", "j", "tu", "nous", "vous", "ce", "c", "ça", "cela",
                "ceci", "l", "d", "qu", "n", "s", "y", "mais", "et", "ou", "donc", "puis", "alors", "ensuite",
                "aujourd", "demain", "hier", "oui", "non", "merci", "voici", "voilà", "si", "quand", "après",
                "avant", "pour", "dans", "en", "à", "au", "aux", "du", "des"])
        case .german, .spanish:
            return Abbreviations(words: common, endingWords: ["es"])
        default:
            return Abbreviations(words: common)
        }
    }
}
