/// A punctuation mark said aloud: "question mark" → "?".
public struct SpokenMark: Sendable, Equatable {
    public let phrases: [String]
    public let mark: String
    /// Words that are often ordinary prose ("trial period", "à ce point") count as the mark
    /// only as the dictation's last words.
    public let onlyAtEnd: Bool
    /// Also an ordinary noun ("the colon", "en punkt"): after a determiner it stays a word.
    public let isNoun: Bool
    /// Words that make the noun part of a noun phrase even without a determiner, so a final
    /// "grace period" or "nästa punkt" stays prose. Kept to a short list of compound modifiers
    /// and common adjectives: a mark said after anything else still converts.
    public let proseAfter: Set<String>

    public init(_ phrases: [String], _ mark: String, onlyAtEnd: Bool = false, isNoun: Bool = false,
                proseAfter: Set<String> = []) {
        self.phrases = phrases
        self.mark = mark
        self.onlyAtEnd = onlyAtEnd
        self.isNoun = isNoun
        self.proseAfter = proseAfter
    }
}

extension Language {
    /// Punctuation said aloud. Words that are mostly something else ("komma", Swedish for "come")
    /// are left out.
    var spokenMarks: [SpokenMark] {
        switch self {
        case .english: [
            SpokenMark(["comma"], ","), SpokenMark(["full stop"], "."), SpokenMark(["period"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "grace", "trial", "time", "billing", "notice", "waiting", "cooling", "probation", "probationary",
                "transition", "transitional", "reporting", "payment", "accounting", "fiscal", "tax", "rest",
                "study", "warranty", "contract", "holding", "lock", "lockup", "same", "whole", "entire",
                "first", "second", "third", "last", "next", "previous", "short", "long", "given", "initial"]),
            SpokenMark(["question mark"], "?"), SpokenMark(["exclamation mark", "exclamation point"], "!"),
            SpokenMark(["colon"], ":", isNoun: true), SpokenMark(["semicolon", "semi colon"], ";")]
        case .swedish: [
            SpokenMark(["kommatecken"], ","), SpokenMark(["punkt"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "nästa", "sista", "första", "andra", "tredje", "samma", "varje", "viktig", "viktiga", "viktigaste",
                "svag", "svaga", "stark", "starka", "enda", "övrig", "övriga", "ny", "nya"]),
            SpokenMark(["frågetecken"], "?"),
            SpokenMark(["utropstecken"], "!"), SpokenMark(["kolon"], ":"), SpokenMark(["semikolon"], ";")]
        case .german: [
            SpokenMark(["komma"], ","), SpokenMark(["punkt"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "nächster", "nächsten", "nächste", "letzter", "letzten", "letzte", "erster", "ersten", "erste",
                "wichtiger", "wichtigen", "wichtige", "springende", "springenden", "schwacher", "schwachen",
                "gleichen", "selben", "jeden", "jeder", "toter", "toten"]),
            SpokenMark(["fragezeichen"], "?"),
            SpokenMark(["ausrufezeichen"], "!"), SpokenMark(["doppelpunkt"], ":"), SpokenMark(["semikolon"], ";")]
        case .french: [
            SpokenMark(["virgule"], ","), SpokenMark(["point final"], "."), SpokenMark(["point"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "bon", "mauvais", "dernier", "premier", "prochain", "seul", "même", "chaque", "autre", "petit",
                "gros", "grand", "fort", "faible", "quel"]),
            SpokenMark(["point d'interrogation"], "?"), SpokenMark(["point d'exclamation"], "!"),
            SpokenMark(["deux-points", "deux points"], ":"), SpokenMark(["point-virgule", "point virgule"], ";")]
        case .spanish: [
            SpokenMark(["coma"], ","), SpokenMark(["punto final", "punto y seguido"], "."),
            SpokenMark(["signo de interrogación"], "?"), SpokenMark(["signo de exclamación"], "!"),
            SpokenMark(["dos puntos"], ":"), SpokenMark(["punto y coma"], ";")]
        case .italian: [
            SpokenMark(["virgola"], ","), SpokenMark(["punto fermo"], "."), SpokenMark(["punto interrogativo"], "?"),
            SpokenMark(["punto esclamativo"], "!"), SpokenMark(["due punti"], ":"), SpokenMark(["punto e virgola"], ";")]
        case .portuguese: [
            SpokenMark(["vírgula"], ","), SpokenMark(["ponto final"], "."), SpokenMark(["ponto de interrogação"], "?"),
            SpokenMark(["ponto de exclamação"], "!"), SpokenMark(["dois pontos"], ":"), SpokenMark(["ponto e vírgula"], ";")]
        case .danish: [
            SpokenMark(["komma"], ","), SpokenMark(["punktum"], "."), SpokenMark(["spørgsmålstegn"], "?"),
            SpokenMark(["udråbstegn"], "!"), SpokenMark(["kolon"], ":"), SpokenMark(["semikolon"], ";")]
        case .dutch: [
            SpokenMark(["komma"], ","), SpokenMark(["punt"], ".", onlyAtEnd: true, isNoun: true, proseAfter: [
                "belangrijk", "belangrijke", "volgend", "volgende", "laatste", "eerste", "zwak", "zwakke", "sterk",
                "sterke", "elk", "ieder", "goed", "goede", "zelfde", "nieuw", "nieuwe", "dood", "dode"]),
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
}
