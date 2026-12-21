import Core
import Testing
@testable import Cleanup

struct CleanupGuardTests {
    let rambling = "um so I was thinking we could uh maybe meet on on Tuesday no wait Wednesday at three you know"
    let corrected = "I was thinking we could meet on Wednesday at three."

    @Test func acceptsPolishedSelfCorrection() {
        #expect(CleanupGuard.check(original: rambling, cleaned: corrected, level: .polished) == .accept)
    }

    @Test func rejectsAnAnswer() {
        let verdict = CleanupGuard.check(original: "what time is it in tokyo right now",
                                         cleaned: "It is currently 3 PM in Tokyo.", level: .polished)
        #expect(verdict != .accept)
    }

    @Test func rejectsAPreamble() {
        let verdict = CleanupGuard.check(original: "hello there",
                                         cleaned: "Here is the cleaned text: Hello there.", level: .light)
        #expect(verdict != .accept)
    }

    @Test func lightRejectsADroppedClauseThatPolishedAllows() {
        let original = "send the report to Anna and also copy Erik on it please"
        let cleaned = "Send the report to Anna."
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .light) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished) == .accept)
    }

    @Test func lightMustKeepWordsOnlyPolishedMayTreatAsFillers() {
        let original = "can you tell me where the keys are"
        let cleaned = "Can tell me where the keys are?"
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .light) != .accept)
        #expect(CleanupGuard.check(original: "so like you know we should go",
                                   cleaned: "So we should go.", level: .polished) == .accept)
    }

    @Test func rejectsEmpty() {
        #expect(CleanupGuard.check(original: "hello there", cleaned: "  ", level: .polished) != .accept)
    }

    @Test func acceptsSwedishFillerRemoval() {
        #expect(CleanupGuard.check(
            original: "öh kan du skicka eh rapporten till mig innan lunch alltså imorgon typ",
            cleaned: "Kan du skicka rapporten till mig innan lunch imorgon?", level: .light) == .accept)
    }

    @Test func acceptsSwedishSpellingNormalisation() {
        // Review I4: "imorgon" → "i morgon" is the same words.
        #expect(CleanupGuard.check(original: "ska vi ses imorgon på kontoret",
                                   cleaned: "Ska vi ses i morgon på kontoret?", level: .light) == .accept)
    }

    @Test func acceptsSpokenNumbersWrittenAsDigits() {
        #expect(CleanupGuard.check(original: "let's meet at two thirty pm",
                                   cleaned: "Let's meet at 2:30 PM.", level: .light) == .accept)
    }

    @Test func rejectsAnAnswerWithDigitsWhenNoNumberWasSpoken() {
        // Real model output seen in Task-4 tests after the I4 change: it answered the question.
        #expect(CleanupGuard.check(original: "what time is it in tokyo right now",
                                   cleaned: "It is 3:15 pm in Tokyo right now.", level: .polished) != .accept)
    }

    @Test func rejectsAQuestionTurnedIntoAStatement() {
        #expect(CleanupGuard.check(original: "vad är klockan i tokyo just nu",
                                   cleaned: "Klockan är sent i Tokyo just nu.", level: .polished) != .accept)
    }

    @Test func keepsAQuestionAsAQuestion() {
        #expect(CleanupGuard.check(original: "um what time is it in tokyo right now",
                                   cleaned: "What time is it in Tokyo right now?", level: .polished) == .accept)
    }

    @Test func acceptsDatesAsDigits() {
        #expect(CleanupGuard.check(original: "we meet on the fifth of may", cleaned: "We meet on 5 May.",
                                   level: .polished, rules: Language.english.rules) == .accept)
        #expect(CleanupGuard.check(original: "vi ses den femte maj", cleaned: "Vi ses den 5 maj.",
                                   level: .polished, rules: Language.swedish.rules) == .accept)
        #expect(CleanupGuard.check(original: "we meet on the fifth of may", cleaned: "We meet on the 5th of May.",
                                   level: .light, rules: Language.english.rules) == .accept)
    }

    @Test func acceptsPercentAndTimeAtLight() {
        #expect(CleanupGuard.check(original: "it went up twenty five percent", cleaned: "It went up 25%.",
                                   level: .polished, rules: Language.english.rules) == .accept)
        #expect(CleanupGuard.check(original: "see you at three thirty", cleaned: "See you at 3:30.",
                                   level: .light, rules: Language.english.rules) == .accept)
    }

    @Test func digitsWithoutSpokenNumbersStillRejected() {
        #expect(CleanupGuard.check(original: "you may want to check the clock in tokyo",
                                   cleaned: "It is 3:15 pm in Tokyo.", level: .polished,
                                   rules: Language.english.rules) != .accept)
    }

    /// Ordinals that are everyday words ("andra" = others, "secondo" = according to) don't allow digits.
    @Test func everydayOrdinalsDontAllowDigits() {
        // Light must keep every word: "andra" turned into a digit is a dropped word, not a number.
        #expect(CleanupGuard.check(original: "de andra kommer sent idag", cleaned: "De 2 kommer sent idag.",
                                   level: .light, rules: Language.swedish.rules) != .accept)
        let everyday: [(Language, String)] = [(.swedish, "andra"), (.danish, "anden"), (.italian, "secondo"),
                                              (.portuguese, "segundo"), (.portuguese, "segunda")]
        let stillNumbers = everyday.filter { $0.0.rules.numberWords.contains($0.1) }.map(\.1)
        #expect(stillNumbers.isEmpty)
    }

    static let grammarFixes: [(String, String)] = [
        ("He go to the store yesterday and buyed some milk.", "He went to the store yesterday and bought some milk."),
        ("I has a apple. Their going to the park.", "I have an apple. They're going to the park."),
        ("She don't like it, its to late.", "She doesn't like it, it's too late."),
        ("Jag har en stort hus och hon gillar honom bil.", "Jag har ett stort hus och hon gillar hans bil."),
        ("Vi ska köpa en äpple imorgon.", "Vi ska köpa ett äpple imorgon."),
        ("Han har inte ätit något mat idag.", "Han har inte ätit någon mat idag."),
        ("Ich habe ein großer Hund und er sind sehr nett.", "Ich habe einen großen Hund und er ist sehr nett."),
        ("she do it", "She does it."),   // short verbs: "do"/"does", "go"/"goes"
        ("it go well", "It goes well."),
    ]

    @Test(arguments: grammarFixes)
    func grammarFixesPassLightWithGrammarOn(original: String, fixed: String) {
        let on = CleanupGuard.check(original: original, cleaned: fixed, level: .light, grammar: true)
        #expect(on == .accept)
        let off = CleanupGuard.check(original: original, cleaned: fixed, level: .light, grammar: false)
        #expect(off != .accept)
    }

    /// Grammar mode doesn't let an answer or added content through.
    @Test func grammarModeStillRejectsAddedContent() {
        let added = CleanupGuard.check(original: "send the report today",
                                       cleaned: "Send the report today and also book a flight to Paris for me.",
                                       level: .light, grammar: true)
        #expect(added != .accept)
        let answered = CleanupGuard.check(original: "what time is it in tokyo right now",
                                          cleaned: "It is 3 pm in Tokyo.", level: .polished, grammar: true)
        #expect(answered != .accept)
    }

    @Test func nearWords() {
        #expect(CleanupGuard.isNear("have", "has"))
        #expect(!CleanupGuard.isNear("bought", "buyed"))   // 4 edits: counted as new, within the 20 % limit
        #expect(CleanupGuard.isNear("an", "a"))
        #expect(CleanupGuard.isNear("doesn", "don"))
        #expect(!CleanupGuard.isNear("went", "go"))
        #expect(!CleanupGuard.isNear("hans", "honom"))
        // Cleanup pass: two-letter words are only near with one letter changed ("on" isn't "me").
        #expect(!CleanupGuard.isNear("on", "me"))
        #expect(!CleanupGuard.isNear("re", "to"))
        #expect(CleanupGuard.isNear("to", "too"))
    }

    // MARK: Swedish IT terms

    /// The model's repairs of real KB-Whisper mishearings from a read-aloud stand-up.
    @Test(arguments: [
        ("Jag mergade puller-orchestern igår kväll", "Jag mergade pull requesten igår kväll."),
        ("En av poddarna i kubenetesklustret kraschade", "En av poddarna i Kubernetes-klustret kraschade."),
        ("Vi flyttar loggarna från Elastic Search", "Vi flyttar loggarna från Elasticsearch."),
        ("Jag har skapat en ticket i Gira och lagt den i backloggen", "Jag har skapat en ticket i Jira och lagt den i backloggen."),
        ("De gamla endpoints är markerade som deprockated", "De gamla endpoints är markerade som deprecated."),
        ("Rotorsaken var en bugg i sessioner i Readis", "Rotorsaken var en bugg i sessioner i Redis."),
    ])
    func lightAcceptsATermRepair(heard: String, repaired: String) {
        #expect(CleanupGuard.check(original: heard, cleaned: repaired, level: .light, terms: true) == .accept)
    }

    @Test func termRepairsOnlyWhenAsked() {
        #expect(CleanupGuard.check(original: "Jag mergade puller-orchestern igår kväll",
                                   cleaned: "Jag mergade pull requesten igår kväll.", level: .light) != .accept)
    }

    /// A real word is what was said: "ploga åkern" never becomes "deploya åkern".
    @Test func aKnownWordIsNeverRepairedIntoATerm() {
        let verdict = CleanupGuard.check(original: "Vi ska ploga åkern i morgon", cleaned: "Vi ska deploya åkern i morgon.",
                                         level: .light, terms: true, isKnownWord: { $0 == "ploga" })
        #expect(verdict != .accept)
    }

    /// A misheard word that isn't a real word may become any close word, listed term or not.
    @Test func anUnknownWordMayBecomeAnUnlistedTerm() {
        let known: (String) -> Bool = { ["till", "vi", "kör", "nu"].contains($0) }
        #expect(CleanupGuard.check(original: "Vi kör Ansibel nu", cleaned: "Vi kör Ansible nu.",
                                   level: .light, terms: true, isKnownWord: known) == .accept)
        #expect(CleanupGuard.check(original: "Vi kör Ansibel nu", cleaned: "Vi kör Ansible och Puppet nu.",
                                   level: .light, terms: true, isKnownWord: known) != .accept)
    }

    /// Real words the recogniser heard ("puller", "Gira") may still be terms when very close.
    @Test func aKnownWordVeryCloseToATermIsRepaired() {
        let known: (String) -> Bool = { ["puller", "gira", "quad"].contains($0) }
        #expect(CleanupGuard.check(original: "Jag mergade puller-orchestern igår kväll", cleaned: "Jag mergade pull requesten igår kväll.",
                                   level: .light, terms: true, isKnownWord: known) == .accept)
        #expect(CleanupGuard.check(original: "Jag har skapat en ticket i Gira", cleaned: "Jag har skapat en ticket i Jira.",
                                   level: .light, terms: true, isKnownWord: known) == .accept)
        // Two letters off a real word: left to the personal dictionary.
        #expect(CleanupGuard.check(original: "Fixen ligger för Quad Review", cleaned: "Fixen ligger för code review.",
                                   level: .light, terms: true, isKnownWord: known) != .accept)
    }

    /// Apple's model added this sentence to a line that ended "Vi skickar också".
    @Test func termsDoNotExcuseAnInventedSentence() {
        let verdict = CleanupGuard.check(original: "Det sparar ungefär 30 % av fakturan. Vi skickar också",
                                         cleaned: "Det sparar ungefär 30 % av fakturan. Vi skickar också en pull request till Kubernetes-klustret.",
                                         level: .light, terms: true)
        #expect(verdict != .accept)
    }

    // MARK: Meaning flips and answers

    /// The one free new word must never be a negation: that flips the meaning.
    @Test(arguments: [
        (Language.english, "I will attend the meeting tomorrow", "I will not attend the meeting tomorrow."),
        (.english, "we can ship the release on friday", "We can't ship the release on Friday."),
        (.english, "we can ship the release on friday", "We can never ship the release on Friday."),
        (.swedish, "vi kan skicka releasen på fredag", "Vi kan inte skicka releasen på fredag."),
        (.swedish, "vi kan skicka releasen på fredag", "Vi kan aldrig skicka releasen på fredag."),
        (.german, "wir können das release am freitag liefern", "Wir können das Release am Freitag nicht liefern."),
        (.german, "ich habe zeit für das treffen morgen", "Ich habe keine Zeit für das Treffen morgen."),
        (.french, "je vais venir à la réunion demain", "Je vais pas venir à la réunion demain."),
        (.french, "je vais venir à la réunion demain", "Je vais jamais venir à la réunion demain."),
        (.spanish, "vamos a enviar la versión el viernes", "No vamos a enviar la versión el viernes."),
        (.italian, "possiamo spedire la versione venerdì", "Non possiamo spedire la versione venerdì."),
        (.portuguese, "vamos enviar a versão na sexta", "Não vamos enviar a versão na sexta."),
        (.danish, "vi kan sende versionen på fredag", "Vi kan ikke sende versionen på fredag."),
        (.dutch, "we kunnen de versie vrijdag sturen", "We kunnen de versie vrijdag niet sturen."),
        (.dutch, "ik heb tijd voor de vergadering morgen", "Ik heb geen tijd voor de vergadering morgen."),
    ])
    func rejectsAnAddedNegation(language: Language, original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .light, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .light,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// A negation that was said may stay, or change form ("cannot" → "can't").
    @Test func keepsASpokenNegation() {
        #expect(CleanupGuard.check(original: "um I will not attend the meeting tomorrow",
                                   cleaned: "I will not attend the meeting tomorrow.", level: .light) == .accept)
        #expect(CleanupGuard.check(original: "she cannot come to the party tonight",
                                   cleaned: "She can't come to the party tonight.", level: .polished, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "öh vi kan inte skicka releasen på fredag",
                                   cleaned: "Vi kan inte skicka releasen på fredag.", level: .light) == .accept)
    }

    /// An answer after the question mark: the question is kept, and answered too.
    @Test func rejectsAnAnswerAfterTheQuestion() {
        #expect(CleanupGuard.check(original: "what is the capital of france",
                                   cleaned: "What is the capital of France? Paris.", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "what is the capital of france",
                                   cleaned: "Paris. What is the capital of France?", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "vad är huvudstaden i frankrike",
                                   cleaned: "Vad är huvudstaden i Frankrike? Paris.", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "was ist die hauptstadt von frankreich",
                                   cleaned: "Was ist die Hauptstadt von Frankreich? Paris.", level: .light,
                                   rules: Language.german.rules) != .accept)
        #expect(CleanupGuard.check(original: "what is the capital of france",
                                   cleaned: "What is the capital of France?", level: .light) == .accept)
    }

    /// A question after a lead-in ("so", "okay", "så") or after a full stop is still a question.
    @Test func findsAQuestionAfterALeadIn() {
        #expect(CleanupGuard.check(original: "so what is the capital of france",
                                   cleaned: "Paris is the capital of France.", level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "okay so what is the capital of france",
                                   cleaned: "Paris is the capital of France.", level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "thanks for the update. what time is the meeting",
                                   cleaned: "Thanks for the update. The meeting is at noon.", level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "så vad är klockan i tokyo",
                                   cleaned: "Klockan är sent i Tokyo.", level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "alors quelle est la capitale de la france",
                                   cleaned: "La capitale de la France est Paris.", level: .polished,
                                   rules: Language.french.rules) != .accept)
        #expect(CleanupGuard.check(original: "so what is the capital of france",
                                   cleaned: "So what is the capital of France?", level: .polished) == .accept)
    }

    /// A question word starting a later sentence is often a statement: no "?" needed, but
    /// still no new words.
    @Test func aLaterSentenceWithAQuestionWordMayBeAStatement() {
        #expect(CleanupGuard.check(original: "i will call you. when you arrive let me know",
                                   cleaned: "I will call you. When you arrive, let me know.", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "jag ringer dig. när du kommer fram säg till",
                                   cleaned: "Jag ringer dig. När du kommer fram, säg till.", level: .polished,
                                   rules: Language.swedish.rules) == .accept)
    }

    /// A filler sound before the question word doesn't make the question any less clear.
    @Test func aFillerSoundBeforeAQuestionKeepsItAQuestion() {
        #expect(CleanupGuard.check(original: "um is it raining", cleaned: "It is raining.", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "uh what time is it", cleaned: "It is noon.", level: .polished) != .accept)
    }

    /// A "?" the recogniser wrote marks a question, whatever word starts it.
    @Test func theOriginalsQuestionMarkMakesAQuestion() {
        #expect(CleanupGuard.check(original: "you are coming to the meeting tomorrow?",
                                   cleaned: "You are coming to the meeting tomorrow.", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "can you tell me the time?",
                                   cleaned: "You can tell me the time.", level: .polished) != .accept)
    }

    /// "Do", "can" and Dutch "zijn" start statements as often as questions.
    @Test func anAmbiguousFirstWordIsNotAQuestion() {
        #expect(CleanupGuard.check(original: "do the dishes before dinner tonight",
                                   cleaned: "Do the dishes before dinner tonight.", level: .light) == .accept)
        #expect(CleanupGuard.check(original: "can openers are in the second drawer",
                                   cleaned: "Can openers are in the second drawer.", level: .light) == .accept)
        #expect(CleanupGuard.check(original: "zijn auto staat voor de deur", cleaned: "Zijn auto staat voor de deur.",
                                   level: .light, rules: Language.dutch.rules) == .accept)
        #expect(CleanupGuard.check(original: "can you send me the file", cleaned: "Can you send me the file?",
                                   level: .light) == .accept)
    }

    /// Still a question when it reads as one: no answer may be added.
    @Test func anAmbiguousQuestionIsStillNotAnswered() {
        #expect(CleanupGuard.check(original: "can you tell me who won the game",
                                   cleaned: "Can you tell me who won the game? Arsenal.", level: .light) != .accept)
        #expect(CleanupGuard.check(original: "can you tell me who won the game",
                                   cleaned: "Can you tell me who won the game. Arsenal.", level: .light) != .accept)
    }

    /// Danish "to" (two) is English "to": an English dictation mustn't allow digits from it.
    @Test func aMergedNumberWordThatIsAnOrdinaryWordAllowsNoDigits() {
        let merged = LanguageRules.merged([.english, .danish])
        #expect(CleanupGuard.check(original: "remind me to call the bank",
                                   cleaned: "Remind me to call the bank at 3:15.", level: .light, rules: merged) != .accept)
    }

    // MARK: Answers from the dictation's own words (bug check 2)

    /// A yes/no question rewritten as a statement is an answer, even with no new words.
    @Test(arguments: [
        (Language.english, "can you tell me if the store is open today", "The store is open today."),
        (.english, "do you know if it is raining", "It is raining."),
        (.english, "can you check whether the door is locked", "The door is locked."),
        (.english, "so is the store open today", "The store is open today."),
        (.english, "okay is the store open today", "The store is open today."),
        (.dutch, "zijn de winkels vandaag open", "De winkels zijn vandaag open."),
        (.swedish, "så är affären öppen i dag", "Affären är öppen i dag."),
        (.german, "also kannst du mir sagen ob der laden heute offen ist", "Der Laden ist heute offen."),
        (.french, "alors est ce que le magasin est ouvert aujourd'hui", "Le magasin est ouvert aujourd'hui."),
        (.spanish, "entonces puedes decirme si la tienda está abierta hoy", "La tienda está abierta hoy."),
        (.italian, "allora puoi dirmi se il negozio è aperto oggi", "Il negozio è aperto oggi."),
        (.portuguese, "então pode me dizer se a loja está aberta hoje", "A loja está aberta hoje."),
        (.danish, "så kan du sige om butikken er åben i dag", "Butikken er åben i dag."),
    ])
    func rejectsAYesNoQuestionTurnedIntoAStatement(language: Language, original: String, answer: String) {
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// Keeping the question's word order without "?" is a punctuation miss, not an answer.
    @Test func keepsAnAmbiguousQuestionsWordOrder() {
        #expect(CleanupGuard.check(original: "so is the store open today",
                                   cleaned: "So is the store open today.", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "can you check whether the door is locked",
                                   cleaned: "Can you check whether the door is locked?", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "do the dishes and then can you call me",
                                   cleaned: "Do the dishes. Then can you call me?", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "zijn de winkels vandaag open", cleaned: "Zijn de winkels vandaag open?",
                                   level: .polished, rules: Language.dutch.rules) == .accept)
    }

    /// An indirect question ("tell me what…") gets no new words: one is the answer.
    @Test(arguments: [
        (Language.english, "tell me what the capital of france is", "The capital of France is Paris."),
        (.english, "tell me what the capital of france is", "Tell me what the capital of France is: Paris."),
        (.swedish, "berätta vad huvudstaden i frankrike är", "Huvudstaden i Frankrike är Paris."),
        (.german, "sag mir was die hauptstadt von frankreich ist", "Die Hauptstadt von Frankreich ist Paris."),
        (.french, "dis moi quelle est la capitale de la france", "La capitale de la France est Paris."),
        (.spanish, "dime cuál es la capital de francia", "La capital de Francia es París."),
        (.italian, "dimmi qual è la capitale della francia", "La capitale della Francia è Parigi."),
        (.portuguese, "diga me qual é a capital da frança", "A capital da França é Paris."),
        (.danish, "sig mig hvad hovedstaden i frankrig er", "Hovedstaden i Frankrig er Paris."),
        (.dutch, "vertel me wat de hoofdstad van frankrijk is", "De hoofdstad van Frankrijk is Parijs."),
    ])
    func rejectsAnAnsweredIndirectQuestion(language: Language, original: String, answer: String) {
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .light, rules: language.rules,
                                   grammar: true) != .accept)
    }

    /// Words like "where" and "when" in ordinary sentences still pass a faithful cleanup.
    @Test func ordinarySentencesWithQuestionWordsPass() {
        #expect(CleanupGuard.check(original: "um the place where we met was lovely",
                                   cleaned: "The place where we met was lovely.", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "call me when you arrive", cleaned: "Call me when you arrive.",
                                   level: .light) == .accept)
        #expect(CleanupGuard.check(original: "ich weiß nicht ob er kommt", cleaned: "Ich weiß nicht, ob er kommt.",
                                   level: .light, rules: Language.german.rules) == .accept)
        #expect(CleanupGuard.check(original: "tell me what you think", cleaned: "Tell me what you think.",
                                   level: .polished) == .accept)
    }

    /// A dropped negation flips the meaning as much as an added one.
    @Test(arguments: [
        (Language.english, "I can't come to the meeting tomorrow", "I can come to the meeting tomorrow."),
        (.english, "we will not ship the release on friday", "We will ship the release on Friday."),
        (.swedish, "jag kommer inte på mötet i morgon", "Jag kommer på mötet i morgon."),
        (.german, "ich komme morgen nicht zum Treffen", "Ich komme morgen zum Treffen."),
        (.french, "je viens pas à la réunion demain", "Je viens à la réunion demain."),
        (.spanish, "no vamos a enviar la versión el viernes", "Vamos a enviar la versión el viernes."),
        (.italian, "non possiamo spedire la versione venerdì", "Possiamo spedire la versione venerdì."),
        (.portuguese, "não vamos enviar a versão na sexta", "Vamos enviar a versão na sexta."),
        (.danish, "vi kan ikke sende versionen på fredag", "Vi kan sende versionen på fredag."),
        (.dutch, "we kunnen de versie vrijdag niet sturen", "We kunnen de versie vrijdag sturen."),
    ])
    func rejectsADroppedNegation(language: Language, original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .light, rules: language.rules,
                                   grammar: true) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// A negation may change form or lose a stutter; a self-correction's "no" may go.
    @Test func acceptsANegationThatOnlyChangesForm() {
        #expect(CleanupGuard.check(original: "I don't know where it is", cleaned: "I do not know where it is.",
                                   level: .light, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "I do not know the answer", cleaned: "I don't know the answer.",
                                   level: .light, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "she can't come to the party tonight",
                                   cleaned: "She cannot come to the party tonight.", level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "we will not go there", cleaned: "We won't go there.",
                                   level: .polished, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "I don't I don't think so", cleaned: "I don't think so.",
                                   level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "send it on tuesday no sorry wednesday", cleaned: "Send it on Wednesday.",
                                   level: .polished) == .accept)
    }

    /// "T" is a negation only in a contraction ("can't"), not in "T-shirt".
    @Test func aTShirtIsNotANegation() {
        #expect(CleanupGuard.check(original: "I bought a new tee shirt", cleaned: "I bought a new T-shirt.",
                                   level: .polished) == .accept)
    }

    // MARK: Over-rejections from the review of bug check 2

    /// A question word without an asking lead-in ("tell me", "berätta") is ordinary prose: the
    /// usual new-word allowance applies and a rewrite may drop or move it.
    @Test(arguments: [
        (Language.swedish, "jag var hemma igår och läste", "Jag var hemma igår och läste lite.", CleanupLevel.polished),
        (.italian, "penso che è giusto", "Penso che sia giusto.", .polished),
        (.english, "if we uh let's meet on monday instead", "Let's meet on Monday instead.", .polished),
        (.english, "I'll be late. When you arrive, call me", "I'll be late. Call me when you arrive.", .polished),
        (.portuguese, "acho que como bem em casa", "Acho que como muito bem em casa.", .polished),
        (.dutch, "ik ga of ik blijf thuis vandaag", "Ik ga, of ik blijf vandaag gewoon thuis.", .polished),
        (.german, "ich weiß dass er was mitbringt", "Ich weiß, dass er etwas mitbringt.", .light),
    ])
    func questionWordsWithoutALeadInAreProse(language: Language, original: String, cleaned: String,
                                             level: CleanupLevel) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: level, rules: language.rules,
                                   grammar: level == .light) == .accept)
    }

    /// With an asking lead-in the question word must stay, wherever the lead-in is.
    @Test(arguments: [
        (Language.english, "please find out when the train leaves", "The train leaves at noon."),
        (.english, "I wonder if the shop is open", "The shop is open."),
        (.swedish, "kolla om affären är öppen", "Affären är öppen."),
        (.italian, "mi chiedo se il negozio è aperto", "Il negozio è aperto."),
        (.dutch, "ik vraag me af of de winkel open is", "De winkel is open."),
    ])
    func rejectsAnAnsweredQuestionAfterALeadIn(language: Language, original: String, answer: String) {
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished, rules: language.rules) != .accept)
    }

    /// A negation said twice or taken back may go; the meaning stays.
    @Test(arguments: [
        (Language.english, "I don't know, I really don't know", "I really don't know."),
        (.english, "I can't, I mean I can come", "I can come."),
        (.swedish, "jag kan inte, jag menar jag kan komma", "Jag kan komma."),
        (.german, "ich kann nicht, ich meine ich kann kommen", "Ich kann kommen."),
        (.french, "je peux pas, je veux dire je peux venir", "Je peux venir."),
        (.spanish, "no puedo, quiero decir puedo ir", "Puedo ir."),
        (.italian, "non posso, cioè posso venire", "Posso venire."),
        (.italian, "non posso, voglio dire posso venire", "Posso venire."),
        (.portuguese, "não posso, quero dizer posso ir", "Posso ir."),
        (.danish, "jeg kan ikke, jeg mener jeg kan komme", "Jeg kan komme."),
        (.dutch, "ik kan niet, ik bedoel ik kan komen", "Ik kan komen."),
    ])
    func acceptsARepeatedOrRetractedNegationDropped(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: language.rules) == .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged([.english, language])) == .accept)
    }

    /// A negation before "I mean" stays unless the speaker restates what it negated; two
    /// different negated predicates both stay.
    @Test(arguments: [
        ("I don't want to go, I mean it", "I want to go, I mean it."),
        ("I can't swim and I can't drive", "I can't swim and I can drive."),
        ("I don't know, I really don't know", "I really know."),
        ("I never liked it, I mean I really liked the start", "I liked it, I mean I really liked the start."),
    ])
    func stillRejectsANegationThatWasMeant(original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished) != .accept)
    }

    // MARK: Over-rejections from the review of bug check 2, round 2

    /// An indirect question's lead-in ("let me know if", "sai che", "kolla om") doesn't take away
    /// the usual new-word allowance: only its question word must stay.
    @Test(arguments: [
        (Language.english, "um so I wanted to send the report let me know if you have questions",
         "So I wanted to send over the report. Let me know if you have questions."),
        (.english, "I'll check when the train leaves and call you", "I'll check when the train leaves and then call you."),
        (.italian, "sai che domani vengo anche io", "Sai che domani vengo anch'io."),
        (.spanish, "sabes que mañana voy a la oficina", "Sabes que mañana también voy a la oficina."),
        (.portuguese, "sabes que amanhã vou ao escritório", "Sabes que amanhã também vou ao escritório."),
        (.swedish, "vi måste kolla om koden igen", "Vi måste kolla om hela koden igen."),
        (.danish, "du skal sige hvad du synes", "Du skal bare sige, hvad du synes."),
        (.german, "ich frage mich ob das klappt", "Ich frage mich, ob das wirklich klappt."),
    ])
    func anIndirectQuestionKeepsTheNewWordAllowance(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) == .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged([.english, language])) == .accept)
    }

    /// With several languages on, one language's asking phrase doesn't pair with another's
    /// question word: English "check … of" isn't Dutch "of" (whether).
    @Test(arguments: [
        ([Language.english, .dutch], "check the status of the deploy and update the ticket",
         "Check the status of the deploy and update the ticket too."),
        ([.english, .german], "check that it was fine and ship it", "Check that it was fine and then ship it."),
        ([.english, .italian], "check the plan come what may and send it",
         "Check the plan, come what may, and then send it."),
    ])
    func askingPhrasesPairOnlyWithTheirOwnLanguage(languages: [Language], original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: Language.english.rules) == .accept, "English alone")
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged(languages)) == .accept)
    }

    /// An indirect question still may not be answered after it, even with its question word kept.
    @Test(arguments: [
        (Language.english, "I wonder if the shop is open", "I wonder if the shop is open. It is."),
        (.english, "please find out when the train leaves", "Please find out when the train leaves: at noon."),
        (.english, "let me know if the shop is open", "Let me know if the shop is open, yes it is."),
        (.swedish, "berätta vad huvudstaden i frankrike är", "Berätta vad huvudstaden i Frankrike är: Paris."),
        (.german, "sag mir was die hauptstadt von frankreich ist", "Sag mir, was die Hauptstadt von Frankreich ist. Paris."),
    ])
    func rejectsAnAnswerAfterAnIndirectQuestion(language: Language, original: String, answer: String) {
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .light, rules: language.rules,
                                   grammar: true) != .accept)
    }

    /// A dropped negated false start without a restart of its word reads exactly like a meant
    /// negation followed by more ("we won't, we promise"): the words can't tell them apart, so it's
    /// rejected and the rule-based cleanup is used (the safe side). A restart that repeats the
    /// word ("I can't, I can come") may still drop it: see the tests around this one.
    @Test(arguments: [
        (Language.english, "I don't, I think we should go", "I think we should go."),
        (.english, "I don't know, I think we should go", "I think we should go."),
        (.english, "I don't — I think we should go", "I think we should go."),
        (.swedish, "jag vill inte, jag tror vi borde gå", "Jag tror vi borde gå."),
        (.german, "ich will nicht, ich glaube wir sollten gehen", "Ich glaube, wir sollten gehen."),
        (.french, "je veux pas, je pense qu'on devrait partir", "Je pense qu'on devrait partir."),
        (.spanish, "no quiero, creo que deberíamos ir", "Creo que deberíamos ir."),
        (.italian, "non voglio, penso che dovremmo andare", "Penso che dovremmo andare."),
        (.portuguese, "não quero, acho que devíamos ir", "Acho que devíamos ir."),
        (.danish, "jeg vil ikke, jeg tror vi skal gå", "Jeg tror, vi skal gå."),
        (.dutch, "ik wil niet, ik denk dat we moeten gaan", "Ik denk dat we moeten gaan."),
    ])
    func aNegatedFalseStartWithoutARestartIsKept(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// A negation before a comma whose clause stays in the rewrite was meant.
    @Test(arguments: [
        ("that is not true, I promise", "That is true, I promise."),
        ("I can't come, sorry", "I can come, sorry."),
        ("I don't want to go, I mean it", "I want to go, I mean it."),
    ])
    func stillRejectsADroppedNegationBeforeAComma(original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished) != .accept)
    }

    /// A model joining two sentences with a comma keeps the second one's question.
    @Test(arguments: [
        (Language.english, "thanks. do you need anything else", "Thanks, do you need anything else."),
        (.english, "thanks. so is the store open today", "Thanks, so is the store open today."),
        (.swedish, "Okej tack. Kan du ringa", "Okej, tack, kan du ringa."),
        (.german, "danke. kann er morgen kommen", "Danke, kann er morgen kommen."),
        (.dutch, "bedankt. kan je me bellen", "Bedankt, kan je me bellen."),
    ])
    func acceptsAQuestionJoinedWithAComma(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) == .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged([.english, language])) == .accept)
    }

    // MARK: Code review of bug check 2, round 3

    /// Two clauses negating the same verb are two negations; only a phrase said again
    /// word for word ("I don't know, I really don't know") is one.
    @Test(arguments: [
        (Language.english, "this is not a bug and it is not a feature", "This is not a bug and it is a feature."),
        (.english, "we can not ship on friday and we can not ship on monday",
         "We can not ship on Friday and we can ship on Monday."),
        (.swedish, "jag kan inte komma och jag kan inte ringa", "Jag kan inte komma och jag kan ringa."),
        (.german, "das ist nicht gut und das ist nicht billig", "Das ist nicht gut und das ist billig."),
    ])
    func rejectsASecondNegationOfTheSameWordDropped(language: Language, original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// A negation followed by an aside ("I do not, honestly, want to go") is not a false start:
    /// the clause goes on after the aside.
    @Test(arguments: [
        (Language.english, "I do not, honestly, want to go", "Honestly, I want to go."),
        (.english, "I don't, honestly, know", "Honestly, I know."),
        (.english, "I never, honestly, liked it", "I liked it."),
        (.swedish, "jag vill inte, ärligt talat, gå dit", "Ärligt talat vill jag gå dit."),
        (.german, "ich will nicht, ehrlich gesagt, gehen", "Ehrlich gesagt, gehen."),
    ])
    func rejectsANegationBeforeAnAsideDropped(language: Language, original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished,
                                   rules: .merged([.english, language])) != .accept)
    }

    /// An indirect question's answer may not be tacked on inside its own clause either, and a
    /// "?" doesn't excuse an answer that drops the question word.
    @Test(arguments: [
        (Language.english, "tell me what the capital of france is", "Tell me what the capital of France is Paris."),
        (.english, "tell me what the capital of france is", "The capital of France is Paris?"),
        (.english, "please find out when the train leaves", "Please find out when the train leaves at noon."),
        (.english, "let me know if the shop is open", "Let me know if the shop is open yes it is."),
        (.swedish, "berätta vad huvudstaden i frankrike är", "Berätta vad huvudstaden i Frankrike är Paris."),
        (.german, "sag mir was die hauptstadt von frankreich ist", "Sag mir, was die Hauptstadt von Frankreich ist Paris."),
    ])
    func rejectsAnAnswerInsideAnIndirectQuestion(language: Language, original: String, answer: String) {
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .polished, rules: language.rules) != .accept)
        #expect(CleanupGuard.check(original: original, cleaned: answer, level: .light, rules: language.rules,
                                   grammar: true) != .accept)
    }

    /// A grammar fix after an indirect question is a word swapped in place, not an answer.
    @Test func acceptsAGrammarFixAfterAnIndirectQuestion() {
        #expect(CleanupGuard.check(original: "let me know if you need anything, I buyed extra milk",
                                   cleaned: "Let me know if you need anything; I bought extra milk.",
                                   level: .light, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "let me know if he go", cleaned: "Let me know if he goes.",
                                   level: .light, grammar: true) == .accept)
    }

    /// A short aside that starts with a pronoun ("you know", "I think") isn't a new clause either.
    @Test(arguments: [
        ("I do not, you know, want to go", "You know, I want to go."),
        ("I do not, I think, want to go", "I think I want to go."),
    ])
    func rejectsANegationBeforeAPronounAsideDropped(original: String, flipped: String) {
        #expect(CleanupGuard.check(original: original, cleaned: flipped, level: .polished) != .accept)
    }

    /// A bare "no" between commas takes back the word before it, like "no wait".
    @Test(arguments: [
        (Language.english, "send it on tuesday, no, wednesday", "Send it on Wednesday."),
        (.spanish, "mándalo el martes, no, el miércoles", "Mándalo el miércoles."),
        (.portuguese, "envia na terça, não, na quarta", "Envia na quarta."),
    ])
    func acceptsABareNoAsACorrection(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) == .accept)
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: .merged([.english, language])) == .accept)
    }

    /// A bare "no" after a question is an answer, not a correction; a double negative fixed by
    /// grammar ("don't have no" → "don't have any") stays rejected: telling it from a dropped
    /// negation would take a guess.
    @Test func stillRejectsADroppedNoThatIsNotACorrection() {
        #expect(CleanupGuard.check(original: "do you want tea? no, thanks", cleaned: "Do you want tea? Thanks.",
                                   level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "send it, no matter what", cleaned: "Send it, matter what.",
                                   level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "I don't have no money", cleaned: "I don't have any money.",
                                   level: .light, grammar: true) != .accept)
    }

    /// A contraction keeps a yes/no opener ("do not" → "don't"), and a dash joins sentences
    /// like a comma.
    @Test func acceptsAnOpenerContractedOrJoinedWithADash() {
        #expect(CleanupGuard.check(original: "do not forget to call mom", cleaned: "Don't forget to call Mom.",
                                   level: .light, grammar: true) == .accept)
        #expect(CleanupGuard.check(original: "That's fine. Do whatever you want", cleaned: "That's fine—do whatever you want.",
                                   level: .polished) == .accept)
        #expect(CleanupGuard.check(original: "That's fine. Do whatever you want", cleaned: "That's fine – do whatever you want.",
                                   level: .polished) == .accept)
    }

    /// A contracted yes/no question ("isn't it raining") still may not become a statement.
    @Test func rejectsAContractedQuestionTurnedIntoAStatement() {
        #expect(CleanupGuard.check(original: "isn't it raining", cleaned: "It isn't raining.", level: .polished) != .accept)
        #expect(CleanupGuard.check(original: "don't you have the keys", cleaned: "You don't have the keys.",
                                   level: .polished) != .accept)
    }

    // MARK: Code review of bug check 2, round 4

    /// A statement that starts with a contraction ("Doesn't matter", "Don't forget") isn't a
    /// question: only one followed by a subject ("isn't it", "don't you") asks.
    @Test(arguments: [
        ("doesn't matter, um, I'll go anyway", "It doesn't matter; I'll go anyway."),
        ("don't forget to call mom tonight", "Don't forget to call Mom tonight."),
        ("can't find my keys anywhere", "I can't find my keys anywhere."),
        ("couldn't open the file", "I couldn't open the file."),
    ])
    func acceptsAStatementStartingWithAContraction(original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished) == .accept)
    }

    /// A contracted opener followed by a subject is still a question.
    @Test(arguments: [
        ("can't we leave now", "We can't leave now."),
        ("couldn't they come tomorrow", "They couldn't come tomorrow."),
        ("doesn't it work", "It doesn't work."),
    ])
    func rejectsAContractedQuestionWithASubjectTurnedIntoAStatement(original: String, statement: String) {
        #expect(CleanupGuard.check(original: original, cleaned: statement, level: .polished) != .accept)
    }

    /// A negated false start said again after more words ("I don't, I really don't know") is
    /// abandoned: the restart keeps its negation.
    @Test(arguments: [
        ("I don't, I really don't know", "I don't know."),
        ("I don't, like, I don't know", "I don't know."),
    ])
    func acceptsANegatedFalseStartRepeatedLater(original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished) == .accept)
    }

    /// The restart's own negation still may not go.
    @Test func stillRejectsARepeatedNegationDroppedEntirely() {
        #expect(CleanupGuard.check(original: "I don't, I really don't know", cleaned: "I really know.",
                                   level: .polished) != .accept)
    }

    // MARK: Review of bug check 2, round 7

    /// A negation followed by a clause that just carries on is meant, not a false start: only a
    /// restart that says the negated word again ("I can't, I can come") may drop it.
    @Test(arguments: [
        (Language.english, "we won't, we promise", "We promise."),
        (.english, "I can't, I'm busy", "I'm busy."),
        (.spanish, "no puedo, tengo trabajo", "Tengo trabajo."),
        (.swedish, "jag kan inte, jag är upptagen", "Jag är upptagen."),
    ])
    func rejectsANegationDroppedBeforeAClauseThatCarriesOn(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) != .accept)
    }

    /// An answer may not come before an indirect question either.
    @Test(arguments: [
        (Language.english, "please check whether the server is down",
         "The server is up; please check whether the server is down."),
        (.swedish, "kan du kolla om servern är nere", "Servern är uppe, kan du kolla om servern är nere?"),
    ])
    func rejectsAnAnswerBeforeAnIndirectQuestion(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) != .accept)
    }

    // MARK: Review of bug check 2, round 8

    /// A stutter across a comma is still one negation that must stay; a negation between commas
    /// other than a bare "no" is meant; a repeated phrase whose both copies stay keeps both "not"s.
    @Test(arguments: [
        (Language.english, "I don't, I don't think so", "I think so."),
        (.english, "it's not, it's not working", "It's working."),
        (.english, "it was, not, a good idea", "It was a good idea."),
        (.swedish, "det var, inte, en bra idé", "Det var en bra idé."),
        (.english, "I don't know. I really don't know.", "I don't know. I really know."),
    ])
    func rejectsANegationHiddenByARepeatOrCommas(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) != .accept)
    }

    // MARK: Review of bug check 2, round 9

    /// A word swapped for another inside an indirect question is a substitution, not an answer.
    @Test(arguments: [
        ("please check if the server's gonna restart tonight", "Please check if the server's going to restart tonight."),
        ("let me know when you wanna meet up for lunch next week", "Let me know when you want to meet up for lunch next week."),
    ])
    func aSubstitutionInsideAnIndirectQuestionIsNoAnswer(original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: Language.english.rules) == .accept)
    }

    // MARK: Review of bug check 2, round 10

    /// Output words that weren't said near the end of the input ("i morgon" for "imorgon") once
    /// crashed the check; an answer after them is still caught.
    @Test func wordsSplitNearTheEndDontCrashTheCheck() {
        #expect(CleanupGuard.check(original: "kolla om han kommer imorgon",
                                   cleaned: "Kolla om han kommer i morgon ja han kommer.",
                                   level: .polished, rules: Language.swedish.rules) != .accept)
    }

    // MARK: Review of bug check 2, round 11

    /// "no wait" corrects only after a pause ("Tuesday, no, wait, Wednesday"); "no wait time" is a
    /// meant negation.
    @Test(arguments: [
        (Language.english, "there's no wait time at the clinic", "There's a wait time at the clinic."),
        (.portuguese, "isso não desculpa o atraso", "Isso desculpa o atraso."),
    ])
    func aSelfCorrectionPhraseWithoutAPauseIsANegation(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) != .accept)
    }

    // MARK: Review of bug check 2, round 12

    /// Kept word for word, "no wait time" keeps its negation on both sides.
    @Test(arguments: [
        (Language.english, "there's no wait time at the clinic", "There's no wait time at the clinic."),
        (.portuguese, "isso não desculpa o atraso", "Isso não desculpa o atraso."),
    ])
    func aKeptNoWaitIsAccepted(language: Language, original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: language.rules) == .accept)
    }

    /// A word added in the asking clause itself, before its phrase, is politeness, not an answer.
    @Test func aWordAddedBeforeTheAskingPhraseIsNoAnswer() {
        #expect(CleanupGuard.check(original: "let me know if it works for you tomorrow",
                                   cleaned: "Please let me know if it works for you tomorrow.",
                                   level: .polished, rules: Language.english.rules) == .accept)
    }

    // MARK: Review of bug check 2, round 13

    /// A self-correction cleaned away is no dropped negation, though its words come up elsewhere.
    @Test func aSelfCorrectionWhoseWordsComeUpElsewhereIsNoNegation() {
        #expect(CleanupGuard.check(original: "I'll call you Tuesday no I mean Wednesday", cleaned: "I'll call you Wednesday.",
                                   level: .polished, rules: Language.english.rules) == .accept)
    }

    /// A grammar fix of a clause's first word next to an indirect question is no answer.
    @Test func aGrammarFixAtAClauseStartIsNoAnswer() {
        #expect(CleanupGuard.check(original: "me and her are coming. tell me what time works for you",
                                   cleaned: "She and I are coming. Tell me what time works for you.",
                                   level: .polished, rules: Language.english.rules, grammar: true) == .accept)
    }

    @Test(arguments: [
        ("tell me if the shop is open today", "Yes. Tell me if the shop is open today."),
        ("tell me what the capital of france is", "Paris is. Tell me what the capital of France is."),
    ])
    func anAnswerAtAClauseStartIsStillCaughtWithGrammar(original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished,
                                   rules: Language.english.rules, grammar: true) != .accept)
    }

    // MARK: Review of bug check 2, round 14

    /// Swedish "var" is "where" and "was": "Var det öppet" asks, and "Det var öppet." answers.
    @Test func aSwedishVarQuestionTurnedIntoAStatementIsCaught() {
        #expect(CleanupGuard.check(original: "Jag ringde affären. Var det öppet", cleaned: "Jag ringde affären. Det var öppet.",
                                   level: .polished, rules: Language.swedish.rules) != .accept)
    }

    // MARK: Review of bug check 2, round 15

    /// A whole clause said twice is no stutter: each copy the rewrite keeps keeps its "not".
    @Test(arguments: [
        ("I don't know. I don't know.", "I don't know. I know."),
        ("it's not mine, it's not mine", "It's not mine, it's mine."),
    ])
    func aClauseSaidTwiceKeepsBothNegations(original: String, cleaned: String) {
        #expect(CleanupGuard.check(original: original, cleaned: cleaned, level: .polished, rules: Language.english.rules) != .accept)
    }

    @Test func aClauseSaidTwiceMayBeSaidOnce() {
        #expect(CleanupGuard.check(original: "I don't know. I don't know.", cleaned: "I don't know.",
                                   level: .polished, rules: Language.english.rules) == .accept)
    }

    /// Only a polite word goes before an asking phrase; an answer there is caught.
    @Test func anAnswerBeforeTheAskingPhraseIsCaught() {
        #expect(CleanupGuard.check(original: "tell me what the capital of France is today please",
                                   cleaned: "Paris so tell me what the capital of France is today please.",
                                   level: .polished, rules: Language.english.rules) != .accept)
    }
}
