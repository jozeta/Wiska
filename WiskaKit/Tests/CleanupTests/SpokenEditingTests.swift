import Core
import Testing
@testable import Cleanup

/// "delete last sentence", "undo that" and punctuation said aloud, in every language.
struct SpokenEditingTests {
    @Test(arguments: [
        ("I like cats. I hate dogs. Delete last sentence. I love birds.", "I like cats. I love birds."),
        ("I like cats. I hate dogs, undo that", "I like cats."),
        ("delete last sentence", ""),
        ("One. Two. Delete last sentence. Delete last sentence. Three.", "Three."),
        ("I want to undo that change", "I want to undo that change"),   // prose after "to"
    ])
    func englishSentenceDeletion(input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: Language.english.rules) == expected)
    }

    @Test(arguments: [
        ("Hello comma how are you question mark", "Hello, how are you?"),
        ("Hello, comma, how are you?", "Hello, how are you?"),
        ("Wait exclamation mark it works full stop", "Wait! It works."),
        ("Three things colon apples semicolon pears", "Three things: apples; pears"),
        ("See you tomorrow period", "See you tomorrow."),
        ("The trial period ends today", "The trial period ends today"),    // "period" only at the end
        ("Please describe the colon", "Please describe the colon"),          // a determiner: prose
    ])
    func englishPunctuation(input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: Language.english.rules) == expected)
    }

    @Test(arguments: [
        (Language.swedish, "Hej kommatecken hur mår du frågetecken", "Hej, hur mår du?"),
        (.swedish, "Jag ska komma imorgon", "Jag ska komma imorgon"),   // "komma" is a verb: not a mark
        (.swedish, "Ett. Två. Radera sista meningen. Tre.", "Ett. Tre."),
        (.german, "Hallo Komma wie geht es dir Fragezeichen", "Hallo, wie geht es dir?"),
        (.german, "Es kostet 3 Komma 5 Euro", "Es kostet 3,5 Euro"),     // a decimal comma
        (.french, "Bonjour virgule ça va point d'interrogation", "Bonjour, ça va?"),
        (.french, "Une liste deux-points pommes point-virgule poires", "Une liste: pommes; poires"),
        (.french, "À ce point je pars", "À ce point je pars"),           // "point" only at the end
        (.spanish, "Hola coma qué tal punto final", "Hola, qué tal."),
        (.italian, "Ciao virgola come stai punto interrogativo", "Ciao, come stai?"),
        (.portuguese, "Olá vírgula tudo bem ponto de interrogação", "Olá, tudo bem?"),
        (.danish, "Hej komma hvordan går det spørgsmålstegn", "Hej, hvordan går det?"),
        (.dutch, "Hallo komma hoe gaat het vraagteken", "Hallo, hoe gaat het?"),
        (.dutch, "Op dit punt stoppen we", "Op dit punt stoppen we"),
    ])
    func everyLanguage(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    // "punkt", "period", "point" and "punt" are nouns too: mid-sentence, or after a word that
    // makes them part of a noun phrase ("grace period", "nästa punkt"), they stay words.
    @Test(arguments: [
        (Language.english, "Let's extend the grace period", "Let's extend the grace period"),
        (.english, "We are in the billing period", "We are in the billing period"),
        (.english, "It happened over a long time period", "It happened over a long time period"),
        (.english, "See you tomorrow period", "See you tomorrow."),
        (.swedish, "Nästa punkt på agendan är budgeten", "Nästa punkt på agendan är budgeten"),
        (.swedish, "Det är en viktig punkt i mötet", "Det är en viktig punkt i mötet"),
        (.swedish, "Vi går vidare till nästa punkt", "Vi går vidare till nästa punkt"),
        (.swedish, "Vi ses imorgon punkt", "Vi ses imorgon."),
        (.swedish, "Hej punkt hur mår du frågetecken", "Hej. Hur mår du?"),
        (.german, "Das ist ein wichtiger Punkt", "Das ist ein wichtiger Punkt"),
        (.german, "Wir sehen uns morgen Punkt", "Wir sehen uns morgen."),
        (.french, "C'est un bon point", "C'est un bon point"),
        (.french, "À demain point", "À demain."),
        (.dutch, "Dat is een belangrijk punt", "Dat is een belangrijk punt"),
        (.dutch, "Tot morgen punt", "Tot morgen."),
    ])
    func nounMarksStayWordsInNounPhrases(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    /// With the language unknown (merged rules) noun phrases stay words too.
    @Test func nounPhrasesStayWordsWithMergedRules() {
        let rules = LanguageRules.merged([.english, .swedish])
        #expect(VoiceCommands.apply("Let's extend the grace period", rules: rules) == "Let's extend the grace period")
        #expect(VoiceCommands.apply("Vi går vidare till nästa punkt", rules: rules) == "Vi går vidare till nästa punkt")
    }

    // Words that often end a sentence don't keep a spoken full stop a word.
    @Test(arguments: [
        (Language.english, "Wait a second period", "Wait a second."),
        (.english, "It's about time period", "It's about time."),
        (.french, "C'est bon point", "C'est bon."),
        (.dutch, "Dat is goed punt", "Dat is goed."),
        (.swedish, "Hon är stark punkt vi går", "Hon är stark. Vi går"),
    ])
    func aFullStopAfterAWordThatEndsSentences(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    // A number before a mark is a decimal only for the language's decimal separator with a
    // number after it too.
    @Test(arguments: [
        (Language.english, "The total is 42 full stop", "The total is 42."),
        (.english, "Can we meet at 5 question mark", "Can we meet at 5?"),
        (.english, "Meet me at 10 comma then lunch", "Meet me at 10, then lunch"),
        (.swedish, "Det kostar 3 komma 5 kronor", "Det kostar 3 komma 5 kronor"),   // "komma" isn't a mark
        (.swedish, "Vi ses klockan 5 frågetecken", "Vi ses klockan 5?"),
        (.swedish, "Summan är 42 kommatecken sedan lunch", "Summan är 42, sedan lunch"),
        (.german, "Es kostet 3 Komma 5 Euro", "Es kostet 3,5 Euro"),
        (.german, "Wir treffen uns um 5 Fragezeichen", "Wir treffen uns um 5?"),
        (.german, "Es sind 42 Komma dann Mittag", "Es sind 42, dann Mittag"),
        (.french, "Le total est 42 point final", "Le total est 42."),
        (.french, "On se voit à 5 point d'interrogation", "On se voit à 5?"),
        (.spanish, "El total es 42 punto final", "El total es 42."),
        (.spanish, "Nos vemos a las 5 signo de interrogación", "Nos vemos a las 5?"),
        (.italian, "Il totale è 42 punto fermo", "Il totale è 42."),
        (.italian, "Ci vediamo alle 5 punto interrogativo", "Ci vediamo alle 5?"),
        (.portuguese, "O total é 42 ponto final", "O total é 42."),
        (.portuguese, "Até às 5 ponto de interrogação", "Até às 5?"),
        (.danish, "Det koster 3 komma 5 kroner", "Det koster 3,5 kroner"),
        (.danish, "Summen er 42 punktum", "Summen er 42."),
        (.dutch, "Het kost 3 komma 5 euro", "Het kost 3,5 euro"),
        (.dutch, "Zien we elkaar om 5 vraagteken", "Zien we elkaar om 5?"),
    ])
    func marksAfterNumbers(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    // Between two numbers, the language's decimal separator writes a decimal; English never
    // uses a decimal comma, so there "comma" is a list comma. Other marks convert as usual.
    @Test(arguments: [
        (Language.english, "count 1 comma 2 comma 3", "count 1, 2, 3"),
        (.english, "Chapter 3 full stop 4 pages", "Chapter 3. 4 pages"),
        (.swedish, "Det kostar 3 kommatecken 5 kronor", "Det kostar 3,5 kronor"),
        (.german, "Es kostet 3 Komma 5 Euro", "Es kostet 3,5 Euro"),
        (.german, "Pi ist etwa 3 Komma 14", "Pi ist etwa 3,14"),
        (.german, "Pi ist etwa 3 Komma 14.", "Pi ist etwa 3,14."),
        (.french, "Ça coûte 3 virgule 5 euros", "Ça coûte 3,5 euros"),
        (.spanish, "Cuesta 3 coma 5 euros", "Cuesta 3,5 euros"),
        (.spanish, "Capítulo 3 punto final 4 páginas", "Capítulo 3. 4 páginas"),
        (.italian, "Costa 3 virgola 5 euro", "Costa 3,5 euro"),
        (.portuguese, "Custa 3 vírgula 5 euros", "Custa 3,5 euros"),
        (.danish, "Det koster 3 komma 5 kroner", "Det koster 3,5 kroner"),
        // "punkt"/"punktum" are also read out as the dot in versions and addresses: the word stays.
        (.swedish, "uppdatera till version 2 punkt 1", "uppdatera till version 2 punkt 1"),
        (.swedish, "adressen är 192 punkt 168 punkt 1 punkt 1", "adressen är 192 punkt 168 punkt 1 punkt 1"),
        (.danish, "opdater til version 2 punktum 1", "opdater til version 2 punktum 1"),
        (.dutch, "Het kost 3 komma 5 euro", "Het kost 3,5 euro"),
        // A chain of them can't be one decimal number: it's a list.
        (.german, "Punkte 1 Komma 2 Komma 3", "Punkte 1, 2, 3"),
        (.german, "Punkte 1 Komma, 2 Komma, 3", "Punkte 1, 2, 3"),   // commas from the recogniser
        (.french, "les points 1 virgule 2 virgule 3", "les points 1, 2, 3"),
        (.swedish, "punkterna 4 kommatecken 5 kommatecken 6 och 7", "punkterna 4, 5, 6 och 7"),
        // Decided per number: a list elsewhere in the dictation leaves a price a decimal.
        (.german, "Es kostet 3 Komma 5 Euro. Punkte 1 Komma 2 Komma 3", "Es kostet 3,5 Euro. Punkte 1, 2, 3"),
        (.german, "Punkte 1 Komma 2 Komma 3 und es kostet 3 Komma 5 Euro", "Punkte 1, 2, 3 und es kostet 3,5 Euro"),
    ])
    func marksBetweenNumbers(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    /// With the language unknown, each spoken mark keeps what its languages agree on: "Komma" is a
    /// decimal in German, Danish and Dutch alike, "comma" a list comma in English. Swedish "komma"
    /// (come) isn't a mark at all, so with Swedish on it stays a word.
    @Test func marksBetweenNumbersWithMergedRules() {
        let rules = LanguageRules.merged([.english, .german])
        #expect(VoiceCommands.apply("count 1 comma 2", rules: rules) == "count 1, 2")
        #expect(VoiceCommands.apply("Es kostet 3 Komma 5 Euro", rules: rules) == "Es kostet 3,5 Euro")
        #expect(VoiceCommands.apply("Es kostet 3 Komma 5 Euro", rules: .merged([.german])) == "Es kostet 3,5 Euro")
        #expect(VoiceCommands.apply("Det koster 3 komma 5 kroner", rules: .merged([.danish, .dutch])) == "Det koster 3,5 kroner")
        #expect(VoiceCommands.apply("Es kostet 3 Komma 5 Euro", rules: .merged([.german, .swedish])) == "Es kostet 3 Komma 5 Euro")
    }

    // Spanish "es" ends sentences ("Así es."): it is no abbreviation, so only the last
    // sentence goes.
    @Test(arguments: [
        (Language.spanish, "Así es. Mañana voy al cine borra la última frase", "Así es."),
        (.spanish, "Eso es. Hoy llueve mucho deshaz eso", "Eso es."),
        (.spanish, "No lo es. Es tarde. Borra la última frase.", "No lo es."),
        (.french, "Il est arrivé à 10 h. Il fait beau. Annule ça", "Il est arrivé à 10 h."),
        (.french, "J'aime le film M. Il est long. Supprime la dernière phrase.", "J'aime le film M."),
    ])
    func sentenceEndingWordsAreNoAbbreviations(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    // Abbreviations belong to their language: Italian "es." (esempio) is one, Spanish "es" ends
    // sentences. With merged rules, one that is an ordinary word in any of the languages doesn't count.
    @Test(arguments: [
        ([Language.italian], "Ciao. Prendi ad es. il treno. Cancella l'ultima frase", "Ciao."),
        ([.italian], "Prendi ad es. il treno. Cancella l'ultima frase", ""),
        ([.italian, .english], "Ciao. Prendi ad es. il treno. Cancella l'ultima frase", "Ciao."),
        ([.italian, .spanish], "Così è. Prendi ad es. il treno. Cancella l'ultima frase", "Così è. Prendi ad es."),
        ([.spanish, .italian], "Así es. Mañana voy al cine borra la última frase", "Así es."),
        ([.english, .swedish], "I like cats. Call Dr. Smith today. Delete last sentence.", "I like cats."),
        // German "es" (it) ends sentences too.
        ([.german, .italian], "Ich mache es. Das war gut. Letzten Satz löschen", "Ich mache es."),
        ([.italian, .german], "Ich mache es. Das war gut. Letzten Satz löschen", "Ich mache es."),
    ])
    func abbreviationsArePerLanguage(languages: [Language], input: String, expected: String) {
        let rules = languages.count == 1 ? languages[0].rules : LanguageRules.merged(languages)
        #expect(VoiceCommands.apply(input, rules: rules) == expected)
    }

    // French "M." is Monsieur before a name. Before a capitalised word that starts sentences
    // ("Il", "Je", "C'est"), it is read as a letter ending the sentence ("le film M. Il est
    // long."): a name like "M. Le Pen" is then cut, the price of keeping titles like "M" intact.
    @Test(arguments: [
        ("Il a vu M. Dupont. Supprime la dernière phrase", ""),
        ("Bonjour. Il a vu M. Dupont. Supprime la dernière phrase", "Bonjour."),
        ("Bonjour. Appelle M. Martin demain. Annule ça", "Bonjour."),
        ("J'aime le film M. C'est long. Supprime la dernière phrase.", "J'aime le film M."),
        ("Voici la lettre m. Je pars. Annule ça", "Voici la lettre m."),
    ])
    func frenchMonsieurBeforeAName(input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: Language.french.rules) == expected)
    }

    // A sentence starts after .!? followed by a space, not inside a decimal or an abbreviation.
    @Test(arguments: [
        (Language.english, "I like cats. It costs 3.5 dollars. Delete last sentence.", "I like cats."),
        (.english, "I like cats. Call Dr. Smith today. Delete last sentence.", "I like cats."),
        (.english, "I like cats. Bring fruit, e.g. apples. Undo that", "I like cats."),
        (.english, "I like cats, dogs etc. I hate fish. Delete last sentence.", "I like cats, dogs etc."),
        (.english, "Line one\nIt costs 3.5 dollars. Undo that", "Line one\n"),
        (.swedish, "Jag gillar katter. Köp frukt, t.ex. äpplen. Radera sista meningen.", "Jag gillar katter."),
        (.swedish, "Jag gillar katter. Det kostar 3.5 kronor. Ångra det", "Jag gillar katter."),
        (.german, "Ich mag Katzen. Ruf Hr. Müller an. Letzten Satz löschen.", "Ich mag Katzen."),
        (.german, "Ich mag Katzen. Kauf Obst, z.B. Äpfel. Mach das rückgängig", "Ich mag Katzen."),
        (.french, "J'aime les chats. Ça coûte 3.5 euros. Supprime la dernière phrase.", "J'aime les chats."),
        (.french, "J'aime les chats. Appelle Mme. Durand. Supprime la dernière phrase.", "J'aime les chats."),
        (.italian, "Mi piacciono i gatti. Chiama il Sig. Rossi. Cancella l'ultima frase.", "Mi piacciono i gatti."),
        (.italian, "Mi piacciono i gatti. Compra frutta, ad es. mele. Annulla quello", "Mi piacciono i gatti."),
        (.spanish, "Me gustan los gatos. Llama al Sr. García. Borra la última frase.", "Me gustan los gatos."),
        (.italian, "Mi piacciono i gatti. Costa 3.5 euro. Annulla quello", "Mi piacciono i gatti."),
        (.portuguese, "Gosto de gatos. Liga ao Dr. Silva. Apaga a última frase.", "Gosto de gatos."),
        (.danish, "Jeg kan lide katte. Køb frugt, f.eks. æbler. Slet sidste sætning.", "Jeg kan lide katte."),
        (.dutch, "Ik hou van katten. Koop fruit, bijv. appels. Verwijder laatste zin.", "Ik hou van katten."),
    ])
    func sentenceDeletionSkipsDecimalsAndAbbreviations(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    // Speech engines may write a typographic apostrophe.
    @Test(arguments: [
        (Language.french, "Bonjour virgule ça va point d’interrogation", "Bonjour, ça va?"),
        (.french, "Super point d’exclamation", "Super!"),
        (.italian, "Ciao. Non mi piace. Cancella l’ultima frase.", "Ciao."),
        (.italian, "Ciao. Non mi piace. Cancella l'ultima frase.", "Ciao."),
    ])
    func typographicApostrophesMatch(language: Language, input: String, expected: String) {
        #expect(VoiceCommands.apply(input, rules: language.rules) == expected)
    }

    @Test func everyLanguageHasMarksAndSentenceDeletion() {
        for language in Language.allCases {
            #expect(language.rules.spokenMarks.count >= 6, "\(language)")
            #expect(!language.rules.deleteSentence.isEmpty, "\(language)")
        }
    }

    @Test func mergedRulesKeepEveryLanguagesCommands() {
        let merged = LanguageRules.merged([.english, .swedish])
        #expect(VoiceCommands.apply("Hej kommatecken hello question mark", rules: merged) == "Hej, hello?")
    }
}
