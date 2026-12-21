/// Everything cleanup needs to know about one language's words. All entries are lower-case.
public struct LanguageRules: Sendable, Equatable {
    /// Never real words: always removed.
    public var fillerSounds: Set<String>
    /// Words Polished may drop as fillers ("like", "typ"); Light must keep them.
    public var softFillers: Set<String>
    /// Fillers only as a phrase ("you know"); each word alone is a real word.
    public var fillerPhrases: [[String]]
    /// A dictation starting with one of these must stay a question.
    public var questionWords: Set<String>
    /// Spoken numbers may legitimately become digits.
    public var numberWords: Set<String>
    public var newLine: [String]
    public var newParagraph: [String]
    public var scratchThat: [String]
    /// A determiner before a command phrase means prose ("a new line of products").
    public var determiners: Set<String>
    /// An infinitive marker before "scratch that" means prose ("to scratch that itch").
    public var infinitiveMarkers: Set<String>
    /// Doubled words that are correct ("I had had enough", "die Frau, die die Zeitung liest").
    public var legitimateRepeats: Set<String>
    /// Punctuation said aloud ("question mark").
    public var spokenMarks: [SpokenMark] = []
    /// Removes the sentence said before it ("delete last sentence", "undo that").
    public var deleteSentence: [String] = []
    /// Words that negate ("not", "inte"; "can't" splits into "can" and "t"). A rewrite that
    /// adds one flips the meaning.
    public var negationWords: Set<String> = []
    /// Words said before a question ("so what is…", "så vad…").
    public var leadIns: Set<String> = []
    /// Start statements as often as questions ("do the dishes", "zijn auto"): a question only
    /// when it reads as one.
    public var ambiguousQuestionWords: Set<String> = []
    /// Question words that ask without starting a sentence when they follow an
    /// `indirectQuestionLeadIns` phrase ("tell me what…", "check whether…"); elsewhere they are
    /// prose ("jag var hemma", "penso che"). As openers they never need a "?" kept.
    public var indirectQuestionWords: Set<String> = []
    /// Self-corrections whose first word is a negation ("no wait"): not a negation of the text.
    public var selfCorrections: [[String]] = []
    /// Phrases that ask for something to be found out ("tell me", "berätta", "ich frage mich"):
    /// a question word just after one makes an indirect question ("tell me what…").
    public var indirectQuestionLeadIns: [[String]] = []
    /// Each language's asking phrases with its own question words: merged rules match within one
    /// language only (English "check … of" isn't Dutch "of", whether).
    public var indirectQuestions: [IndirectQuestions] = []
    /// Phrases that take back what was just said ("I mean", "jag menar").
    public var correctionMarkers: [[String]] = []
    /// Negations that follow the word they negate ("know not", "vet inte"); the others
    /// ("don't know", "no puedo") come before it.
    public var postverbalNegations: Set<String> = []
    /// Subject pronouns ("I", "jag", "ich"): one after a negation's clause breaks off starts a
    /// new clause ("I don't, I think…"), where other words go on with it ("I do not, honestly,
    /// want to").
    public var subjectPronouns: Set<String> = []
    /// Everyday words that are a number or a spoken mark in another language
    /// ("komma" is Swedish for "come", English "fire" is Danish for "four").
    public var otherWords: Set<String> = []
    /// Words whose final dot doesn't end a sentence ("Dr.", Italian "es.").
    public var abbreviations = Abbreviations()

    /// Words that are ordinary prose in this language.
    var ordinaryWords: Set<String> {
        questionWords.union(ambiguousQuestionWords).union(determiners).union(infinitiveMarkers)
            .union(softFillers).union(legitimateRepeats).union(negationWords).union(leadIns).union(otherWords)
            .union(indirectQuestionWords)
    }

    public init(fillerSounds: Set<String>, softFillers: Set<String>, fillerPhrases: [[String]],
                questionWords: Set<String>, numberWords: Set<String>,
                newLine: [String], newParagraph: [String], scratchThat: [String],
                determiners: Set<String>, infinitiveMarkers: Set<String>, legitimateRepeats: Set<String>) {
        self.fillerSounds = fillerSounds
        self.softFillers = softFillers
        self.fillerPhrases = fillerPhrases
        self.questionWords = questionWords
        self.numberWords = numberWords
        self.newLine = newLine
        self.newParagraph = newParagraph
        self.scratchThat = scratchThat
        self.determiners = determiners
        self.infinitiveMarkers = infinitiveMarkers
        self.legitimateRepeats = legitimateRepeats
    }

    static let empty = LanguageRules(fillerSounds: [], softFillers: [], fillerPhrases: [], questionWords: [],
                                     numberWords: [], newLine: [], newParagraph: [], scratchThat: [],
                                     determiners: [], infinitiveMarkers: [], legitimateRepeats: [])

    /// Every listed language's words at once — for text whose language is unknown.
    public static func merged(_ languages: [Language]) -> LanguageRules {
        var all = empty
        for rules in languages.map(\.rules) {
            all.fillerSounds.formUnion(rules.fillerSounds)
            all.softFillers.formUnion(rules.softFillers)
            all.fillerPhrases += rules.fillerPhrases
            all.questionWords.formUnion(rules.questionWords)
            all.numberWords.formUnion(rules.numberWords)
            all.newLine += rules.newLine
            all.newParagraph += rules.newParagraph
            all.scratchThat += rules.scratchThat
            all.determiners.formUnion(rules.determiners)
            all.infinitiveMarkers.formUnion(rules.infinitiveMarkers)
            all.legitimateRepeats.formUnion(rules.legitimateRepeats)
            all.spokenMarks += rules.spokenMarks
            all.deleteSentence += rules.deleteSentence
            all.negationWords.formUnion(rules.negationWords)
            all.leadIns.formUnion(rules.leadIns)
            all.ambiguousQuestionWords.formUnion(rules.ambiguousQuestionWords)
            all.indirectQuestionWords.formUnion(rules.indirectQuestionWords)
            all.selfCorrections += rules.selfCorrections
            all.indirectQuestionLeadIns += rules.indirectQuestionLeadIns
            all.indirectQuestions += rules.indirectQuestions
            all.correctionMarkers += rules.correctionMarkers
            all.postverbalNegations.formUnion(rules.postverbalNegations)
            all.subjectPronouns.formUnion(rules.subjectPronouns)
            all.otherWords.formUnion(rules.otherWords)
        }
        // A filler sound in one language can be a real word in another (English "um" is
        // Portuguese "a"): when the language is unknown, keep the word.
        all.fillerSounds.subtract(all.questionWords.union(all.numberWords).union(all.determiners))
        // Likewise a number or a spoken mark (Danish "to", "komma") that is an ordinary word in
        // another of the languages (English "to", Swedish "komma") stays a word.
        let ordinary = languages.map(\.rules).reduce(into: Set<String>()) { ordinary, rules in
            ordinary.formUnion(rules.ordinaryWords.subtracting(rules.numberWords)
                .subtracting(rules.spokenMarks.flatMap(\.phrases)))
        }
        all.numberWords.subtract(ordinary)
        all.abbreviations = Abbreviations.merged(languages.map(\.rules.abbreviations), ordinaryWords: ordinary)
        let marks = all.spokenMarks
        all.spokenMarks = marks.compactMap { mark in
            let phrases = mark.phrases.filter { !ordinary.contains($0) }
            // Between numbers: what every language with one of these phrases agrees on ("komma" is a
            // decimal in German, Danish and Dutch); unknown, so the word stays, when they differ.
            let sharing = marks.filter { !Set($0.phrases).isDisjoint(with: phrases) }
            let betweenNumbers = Set(sharing.map(\.betweenNumbers)).count == 1 ? mark.betweenNumbers : .unknown
            return phrases.isEmpty ? nil : SpokenMark(phrases, mark.mark, onlyAtEnd: mark.onlyAtEnd, isNoun: mark.isNoun,
                                                             proseAfter: mark.proseAfter, adjectives: mark.adjectives,
                                                             betweenNumbers: betweenNumbers)
        }
        return all
    }

    /// English + Swedish: what cleanup used before languages were configurable.
    public static let `default` = merged([.english, .swedish])
}

extension Language {
    /// The language's cleanup words; spoken ordinals and "percent" may become digits too.
    public var rules: LanguageRules {
        var rules = baseRules
        rules.numberWords.formUnion(formatRules.numberExtras)
        rules.spokenMarks = spokenMarks
        rules.deleteSentence = deleteSentencePhrases
        rules.negationWords = negations
        rules.leadIns = leadIns
        rules.ambiguousQuestionWords = ambiguousQuestionWords
        rules.indirectQuestionWords = indirectQuestionWords
        rules.selfCorrections = selfCorrections
        rules.indirectQuestionLeadIns = indirectQuestionLeadIns.map(Self.phrase)
        rules.indirectQuestions = [IndirectQuestions(leadIns: rules.indirectQuestionLeadIns,
                                                     words: indirectQuestionWords)]
        rules.correctionMarkers = correctionMarkers.map(Self.phrase)
        rules.postverbalNegations = postverbalNegations
        rules.subjectPronouns = subjectPronouns
        rules.otherWords = otherWords
        var abbreviations = abbreviations
        abbreviations.sentenceOpeners.formUnion(rules.ordinaryWords)
        rules.abbreviations = abbreviations
        return rules
    }

    private var negations: Set<String> {
        switch self {
        case .english: ["not", "t", "no", "never", "nor", "neither", "none", "nobody", "nothing", "nowhere",
                        "cannot", "dont", "cant", "wont", "isnt", "arent", "doesnt", "didnt", "wasnt", "werent",
                        "couldnt", "shouldnt", "wouldnt", "hasnt", "havent", "hadnt", "aint"]
        case .swedish: ["inte", "ej", "icke", "aldrig", "ingen", "inget", "inga", "ingenting", "ingenstans"]
        case .german: ["nicht", "nie", "niemals", "kein", "keine", "keinen", "keinem", "keiner", "keines", "nichts",
                       "niemand", "nirgends"]
        // "ne" alone isn't counted: written French adds it to spoken "je sais pas".
        case .french: ["pas", "jamais", "rien", "aucun", "aucune", "guère"]
        case .spanish: ["no", "nunca", "jamás", "nada", "nadie", "ningún", "ninguno", "ninguna", "tampoco", "ni"]
        case .italian: ["non", "mai", "niente", "nulla", "nessuno", "nessuna", "né"]
        case .portuguese: ["não", "nunca", "jamais", "nada", "ninguém", "nenhum", "nenhuma", "nem"]
        case .danish: ["ikke", "aldrig", "ingen", "intet", "ingenting", "ej"]
        case .dutch: ["niet", "geen", "nooit", "niets", "niemand", "nergens"]
        }
    }

    private var leadIns: Set<String> {
        switch self {
        case .english: ["so", "and", "but", "okay", "ok", "oh", "hey", "then"]
        case .swedish: ["så", "och", "men", "okej", "ok", "då"]
        case .german: ["und", "aber", "okay", "na", "so", "dann"]
        case .french: ["alors", "et", "mais", "donc", "bon", "okay"]
        case .spanish: ["entonces", "y", "pero", "vale", "oye"]
        case .italian: ["allora", "e", "ma", "quindi", "ok"]
        case .portuguese: ["então", "e", "mas", "bem", "olha"]
        case .danish: ["så", "og", "men", "okay"]
        case .dutch: ["en", "maar", "oké", "nou"]
        }
    }

    private var ambiguousQuestionWords: Set<String> {
        switch self {
        case .english: ["can", "do"]
        case .dutch: ["zijn"]
        default: []
        }
    }

    private var indirectQuestionWords: Set<String> {
        switch self {
        case .english: ["what", "who", "when", "where", "why", "how", "which", "whether", "if"]
        case .swedish: ["vad", "vem", "när", "var", "varför", "hur", "vilken", "vilket", "vilka", "om", "huruvida"]
        case .german: ["was", "wer", "wann", "wo", "warum", "wie", "welche", "welcher", "welches", "ob"]
        case .french: ["qui", "quoi", "quand", "où", "pourquoi", "comment", "quel", "quelle", "quels", "quelles",
                       "si"]
        case .spanish: ["qué", "quién", "quiénes", "cuándo", "dónde", "cómo", "cuál", "cuáles", "si"]
        case .italian: ["che", "chi", "cosa", "quando", "dove", "perché", "come", "qual", "quale", "quali", "se"]
        case .portuguese: ["que", "quem", "quando", "onde", "porque", "porquê", "como", "qual", "quais", "se"]
        case .danish: ["hvad", "hvem", "hvornår", "hvor", "hvorfor", "hvordan", "hvilken", "hvilket", "hvilke", "om",
                       "hvorvidt"]
        case .dutch: ["wat", "wie", "wanneer", "waar", "waarom", "hoe", "welke", "welk", "of"]
        }
    }

    private var selfCorrections: [[String]] {
        switch self {
        case .english: [["no", "wait"], ["no", "sorry"], ["no", "actually"], ["no", "i", "mean"]]
        case .spanish: [["no", "perdón"]]
        case .portuguese: [["não", "desculpa"]]
        default: []
        }
    }

    /// "dis-moi" → ["dis", "moi"]: phrases as the cleanup guard splits words.
    private static func phrase(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == " " || $0 == "-" }).map(String.init)
    }

    private var indirectQuestionLeadIns: [String] {
        switch self {
        case .english: ["tell me", "tell us", "do you know", "does anyone know", "i wonder", "wondering",
                        "let me know", "let us know", "check", "find out", "figure out", "look up", "ask"]
        case .swedish: ["berätta", "säg", "vet du", "vet ni", "undrar", "kolla", "ta reda på", "fråga"]
        case .german: ["sag mir", "sag uns", "sagen sie mir", "mir sagen", "uns sagen", "weißt du", "wissen sie",
                       "ich frage mich", "frag", "prüf", "prüfe", "finde heraus", "finden sie heraus"]
        case .french: ["dis-moi", "dites-moi", "me dire", "sais-tu", "savez-vous", "tu sais", "vous savez",
                       "je me demande", "demande", "vérifie", "vérifiez"]
        case .spanish: ["dime", "dígame", "decirme", "sabes", "sabe usted", "me pregunto", "pregunta",
                        "comprueba", "averigua"]
        case .italian: ["dimmi", "mi dica", "dirmi", "sai", "sa dirmi", "mi chiedo", "chiedi", "controlla",
                        "verifica"]
        case .portuguese: ["diz-me", "diga-me", "me diga", "me diz", "me dizer", "dizer-me", "sabes", "você sabe",
                           "pergunto-me", "me pergunto", "pergunta", "verifica"]
        case .danish: ["fortæl mig", "sig mig", "sige", "ved du", "ved i", "jeg spekulerer på", "jeg undrer mig",
                       "tjek", "find ud af"]
        case .dutch: ["vertel me", "vertel mij", "zeg me", "zeg mij", "weet je", "weet jij", "weet u",
                      "ik vraag me af", "controleer", "zoek uit"]
        }
    }

    private var correctionMarkers: [String] {
        switch self {
        case .english: ["i mean"]
        case .swedish: ["jag menar"]
        case .german: ["ich meine"]
        case .french: ["je veux dire"]
        case .spanish: ["quiero decir"]
        case .italian: ["cioè", "voglio dire"]
        case .portuguese: ["quero dizer"]
        case .danish: ["jeg mener"]
        case .dutch: ["ik bedoel"]
        }
    }

    private var postverbalNegations: Set<String> {
        switch self {
        case .english: ["not"]
        case .swedish: ["inte", "ej", "icke", "aldrig"]
        case .german: ["nicht", "nie", "niemals"]
        case .french: ["pas", "jamais", "rien"]
        case .danish: ["ikke", "aldrig", "ej"]
        case .dutch: ["niet", "nooit"]
        case .spanish, .italian, .portuguese: []
        }
    }

    private var subjectPronouns: Set<String> {
        switch self {
        case .english: ["i", "we", "you", "he", "she", "it", "they"]
        case .swedish: ["jag", "vi", "du", "ni", "han", "hon", "den", "det", "de", "man"]
        case .german: ["ich", "wir", "du", "ihr", "er", "sie", "es", "man"]
        // "j'pense" splits into "j" and "pense".
        case .french: ["je", "j", "nous", "tu", "vous", "il", "elle", "on", "ils", "elles"]
        case .spanish: ["yo", "nosotros", "nosotras", "tú", "vosotros", "vosotras", "usted", "ustedes", "él",
                        "ella", "ellos", "ellas"]
        case .italian: ["io", "noi", "tu", "voi", "lui", "lei", "loro"]
        case .portuguese: ["eu", "nós", "tu", "você", "vocês", "ele", "ela", "eles", "elas"]
        case .danish: ["jeg", "vi", "du", "i", "han", "hun", "den", "det", "de", "man"]
        case .dutch: ["ik", "wij", "we", "jij", "je", "u", "hij", "zij", "ze", "het", "men", "jullie"]
        }
    }

    private var otherWords: Set<String> {
        switch self {
        case .english: ["fire", "point"]
        case .swedish: ["komma"]
        default: []
        }
    }

    private var baseRules: LanguageRules {
        switch self {
        case .english:
            LanguageRules(
                fillerSounds: ["um", "umm", "uh", "uhm", "erm", "ehm", "hmm"],
                softFillers: ["like", "basically", "actually", "well"],
                fillerPhrases: [["you", "know"]],
                questionWords: ["what", "who", "when", "where", "why", "how", "which", "is", "are", "could",
                                "does"],
                numberWords: ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
                              "ten", "eleven", "twelve", "fifteen", "twenty", "thirty", "forty", "fifty",
                              "hundred", "thousand", "half", "quarter"],
                newLine: ["new line"], newParagraph: ["new paragraph"], scratchThat: ["scratch that"],
                determiners: ["a", "an", "the", "this", "that", "these", "my", "our", "your", "their", "his",
                              "her", "its"],
                infinitiveMarkers: ["to"],
                legitimateRepeats: ["had", "that"])
        case .swedish:
            LanguageRules(
                fillerSounds: ["öh", "eh", "äh", "ehh"],
                softFillers: ["typ", "liksom", "alltså", "asså"],
                fillerPhrases: [],
                questionWords: ["vad", "vem", "när", "var", "varför", "hur", "vilken", "vilket", "vilka", "kan",
                                "är"],
                numberWords: ["noll", "ett", "två", "tre", "fyra", "fem", "sex", "sju", "åtta", "nio", "tio",
                              "elva", "tolv", "femton", "tjugo", "trettio", "fyrtio", "femtio", "hundra",
                              "tusen", "halv", "kvart"],
                newLine: ["ny rad"], newParagraph: ["nytt stycke"], scratchThat: ["stryk det"],
                determiners: ["en", "ett", "den", "det", "denna", "detta", "min", "mitt", "din", "ditt", "vår",
                              "vårt", "er", "ert", "hans", "hennes", "deras", "sin", "sitt"],
                infinitiveMarkers: ["att"],
                legitimateRepeats: [])
        case .german:
            LanguageRules(
                fillerSounds: ["äh", "ähm", "öhm", "hm", "hmm", "ehm"],
                softFillers: ["also", "halt", "quasi", "sozusagen"],
                fillerPhrases: [],
                questionWords: ["was", "wer", "wann", "wo", "warum", "wie", "welche", "welcher", "welches",
                                "kann", "können", "ist", "sind", "hast", "hat"],
                numberWords: ["null", "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun",
                              "zehn", "elf", "zwölf", "fünfzehn", "zwanzig", "dreißig", "vierzig", "fünfzig",
                              "hundert", "tausend", "halb", "viertel"],
                newLine: ["neue zeile"], newParagraph: ["neuer absatz"], scratchThat: ["streich das"],
                determiners: ["ein", "eine", "einen", "einem", "einer", "der", "die", "das", "den", "dem", "des",
                              "dieser", "diese", "dieses", "mein", "meine", "dein", "deine", "unser", "unsere",
                              "ihr", "ihre", "sein", "seine"],
                infinitiveMarkers: ["zu"],
                legitimateRepeats: ["der", "die", "das"])
        case .french:
            LanguageRules(
                fillerSounds: ["euh", "heu", "hum", "hm"],
                softFillers: ["genre", "bah", "ben", "bref", "quoi"],
                fillerPhrases: [],
                questionWords: ["qui", "quoi", "quand", "où", "pourquoi", "comment", "quel", "quelle", "quels",
                                "quelles", "est"],
                numberWords: ["zéro", "un", "une", "deux", "trois", "quatre", "cinq", "six", "sept", "huit",
                              "neuf", "dix", "onze", "douze", "quinze", "vingt", "trente", "quarante",
                              "cinquante", "cent", "mille", "demi", "quart"],
                newLine: ["nouvelle ligne"], newParagraph: ["nouveau paragraphe"], scratchThat: ["efface ça"],
                determiners: ["un", "une", "le", "la", "les", "ce", "cette", "ces", "mon", "ma", "mes", "ton",
                              "ta", "tes", "son", "sa", "ses", "notre", "votre", "leur"],
                infinitiveMarkers: ["de"],
                legitimateRepeats: ["nous", "vous"])
        case .spanish:
            LanguageRules(
                fillerSounds: ["eh", "ehm", "mmm", "hmm"],
                softFillers: ["pues", "bueno", "tipo"],
                fillerPhrases: [["o", "sea"]],
                questionWords: ["qué", "quién", "quiénes", "cuándo", "dónde", "cómo", "cuál", "cuáles", "puedes",
                                "puede", "es"],
                numberWords: ["cero", "uno", "una", "dos", "tres", "cuatro", "cinco", "seis", "siete", "ocho",
                              "nueve", "diez", "once", "doce", "quince", "veinte", "treinta", "cuarenta",
                              "cincuenta", "cien", "mil", "media", "cuarto"],
                newLine: ["nueva línea"], newParagraph: ["nuevo párrafo"], scratchThat: ["borra eso"],
                determiners: ["un", "una", "el", "la", "los", "las", "este", "esta", "estos", "estas", "mi",
                              "mis", "tu", "tus", "su", "sus", "nuestro", "nuestra"],
                infinitiveMarkers: [],
                legitimateRepeats: [])
        case .italian:
            LanguageRules(
                fillerSounds: ["ehm", "eh", "mmm", "uhm"],
                softFillers: ["cioè", "tipo", "insomma", "praticamente"],
                fillerPhrases: [],
                questionWords: ["che", "chi", "cosa", "quando", "dove", "perché", "come", "quale", "quali",
                                "puoi", "è"],
                numberWords: ["zero", "uno", "una", "due", "tre", "quattro", "cinque", "sei", "sette", "otto",
                              "nove", "dieci", "undici", "dodici", "quindici", "venti", "trenta", "quaranta",
                              "cinquanta", "cento", "mille", "mezza", "quarto"],
                newLine: ["nuova riga"], newParagraph: ["nuovo paragrafo"], scratchThat: ["cancella quello"],
                determiners: ["un", "una", "uno", "il", "lo", "la", "i", "gli", "le", "questo", "questa", "mio",
                              "mia", "tuo", "tua", "suo", "sua", "nostro", "nostra"],
                infinitiveMarkers: ["di"],
                legitimateRepeats: [])
        case .portuguese:
            LanguageRules(
                fillerSounds: ["hum", "hã", "ahn", "mmm"],
                softFillers: ["tipo", "pronto", "portanto"],
                fillerPhrases: [["quer", "dizer"]],
                questionWords: ["que", "quem", "quando", "onde", "porque", "porquê", "como", "qual", "quais",
                                "pode", "é"],
                numberWords: ["zero", "um", "uma", "dois", "duas", "três", "quatro", "cinco", "seis", "sete",
                              "oito", "nove", "dez", "onze", "doze", "quinze", "vinte", "trinta", "quarenta",
                              "cinquenta", "cem", "mil", "meia", "quarto"],
                newLine: ["nova linha"], newParagraph: ["novo parágrafo"], scratchThat: ["apaga isso"],
                determiners: ["um", "uma", "o", "a", "os", "as", "este", "esta", "meu", "minha", "teu", "tua",
                              "seu", "sua", "nosso", "nossa"],
                infinitiveMarkers: ["de"],
                legitimateRepeats: [])
        case .danish:
            LanguageRules(
                fillerSounds: ["øh", "øhm", "æh", "hm"],
                softFillers: ["altså", "ligesom"],
                fillerPhrases: [],
                questionWords: ["hvad", "hvem", "hvornår", "hvor", "hvorfor", "hvordan", "hvilken", "hvilket",
                                "hvilke", "kan", "er"],
                numberWords: ["nul", "en", "et", "to", "tre", "fire", "fem", "seks", "syv", "otte", "ni", "ti",
                              "elleve", "tolv", "femten", "tyve", "tredive", "fyrre", "halvtreds", "hundrede",
                              "tusind", "halv", "kvart"],
                newLine: ["ny linje"], newParagraph: ["nyt afsnit"], scratchThat: ["slet det"],
                determiners: ["en", "et", "den", "det", "denne", "dette", "min", "mit", "din", "dit", "vores",
                              "jeres", "hans", "hendes", "deres", "sin", "sit"],
                infinitiveMarkers: ["at"],
                legitimateRepeats: [])
        case .dutch:
            LanguageRules(
                fillerSounds: ["uh", "uhm", "ehm", "eh", "hmm"],
                softFillers: ["dus", "eigenlijk"],
                fillerPhrases: [["zeg", "maar"]],
                questionWords: ["wat", "wie", "wanneer", "waar", "waarom", "hoe", "welke", "welk", "kan", "is"],
                numberWords: ["nul", "een", "één", "twee", "drie", "vier", "vijf", "zes", "zeven", "acht",
                              "negen", "tien", "elf", "twaalf", "vijftien", "twintig", "dertig", "veertig",
                              "vijftig", "honderd", "duizend", "half", "kwart"],
                newLine: ["nieuwe regel"], newParagraph: ["nieuwe alinea"], scratchThat: ["schrap dat"],
                determiners: ["een", "de", "het", "deze", "dit", "die", "dat", "mijn", "jouw", "je", "zijn",
                              "haar", "ons", "onze", "hun"],
                infinitiveMarkers: ["te"],
                legitimateRepeats: [])
        }
    }
}

/// One language's asking phrases ("tell me", "berätta") and the question words that follow them.
public struct IndirectQuestions: Sendable, Equatable {
    public var leadIns: [[String]]
    public var words: Set<String>

    public init(leadIns: [[String]], words: Set<String>) {
        self.leadIns = leadIns
        self.words = words
    }
}
