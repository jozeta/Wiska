import Testing
@testable import Core

struct LanguageRulesTests {
    @Test(arguments: Language.allCases)
    func everyLanguageHasFillersAndCommands(language: Language) {
        let rules = language.rules
        #expect(!rules.fillerSounds.isEmpty)
        #expect(!rules.newLine.isEmpty && !rules.newParagraph.isEmpty && !rules.scratchThat.isEmpty)
        #expect(!rules.questionWords.isEmpty && !rules.numberWords.isEmpty)
    }

    @Test func mergedRulesNeverRemoveAnOrdinaryWord() {
        for a in Language.allCases {
            for b in Language.allCases where a != b {
                let merged = LanguageRules.merged([a, b])
                for language in [a, b] {
                    let words = language.rules.questionWords.union(language.rules.numberWords)
                        .union(language.rules.determiners)
                    let clash = merged.fillerSounds.intersection(words)
                    #expect(clash.isEmpty, "\([a, b]) would remove \(clash) from \(language)")
                }
            }
        }
    }

    @Test func englishUmStaysWhenPortugueseMayBeSpoken() {
        #expect(!LanguageRules.merged([.english, .portuguese]).fillerSounds.contains("um"))
        #expect(Language.english.rules.fillerSounds.contains("um"))
    }

    @Test func englishAndSwedishAreTodaysLists() {
        let merged = LanguageRules.default
        #expect(merged.fillerSounds == ["um", "umm", "uh", "uhm", "erm", "ehm", "hmm", "öh", "eh", "äh", "ehh"])
        #expect(merged.newLine == ["new line", "ny rad"])
        #expect(merged.legitimateRepeats == ["had", "that"])
    }

    @Test func mergedIsTheUnion() {
        let rules = LanguageRules.merged([.german, .french])
        #expect(rules.fillerSounds.isSuperset(of: ["äh", "euh"]))
        #expect(rules.newLine.contains("neue zeile") && rules.newLine.contains("nouvelle ligne"))
    }

    /// With the language unknown, a word that is ordinary in one language ("to", "komma")
    /// is never a number or a punctuation word from another.
    @Test func mergedRulesDropNumbersAndMarksThatAreOrdinaryWords() {
        let englishDanish = LanguageRules.merged([.english, .danish])
        #expect(!englishDanish.numberWords.contains("to"))
        #expect(!englishDanish.numberWords.contains("fire"))
        #expect(englishDanish.numberWords.isSuperset(of: ["two", "tre", "fem"]))
        let swedishDanish = LanguageRules.merged([.swedish, .danish])
        #expect(!swedishDanish.spokenMarks.contains { $0.phrases.contains("komma") })
        #expect(swedishDanish.spokenMarks.contains { $0.phrases.contains("punktum") })
        #expect(!LanguageRules.merged([.swedish, .german]).spokenMarks.contains { $0.phrases.contains("komma") })
        #expect(!LanguageRules.merged([.swedish, .dutch]).spokenMarks.contains { $0.phrases.contains("komma") })
        #expect(LanguageRules.merged([.german, .danish]).spokenMarks.contains { $0.phrases.contains("komma") })
        #expect(Language.danish.rules.numberWords.contains("to"))
    }

    @Test func mergedNumbersAndMarksNeverClashWithAnOrdinaryWord() {
        for a in Language.allCases {
            for b in Language.allCases where a != b {
                let merged = LanguageRules.merged([a, b])
                let marks = Set(merged.spokenMarks.flatMap(\.phrases))
                for language in [a, b] {
                    let rules = language.rules
                    let ordinary = rules.ordinaryWords.subtracting(rules.numberWords)
                        .subtracting(rules.spokenMarks.flatMap(\.phrases))
                    #expect(merged.numberWords.isDisjoint(with: ordinary), "\([a, b]) numbers clash in \(language)")
                    #expect(marks.isDisjoint(with: ordinary), "\([a, b]) marks clash in \(language)")
                }
            }
        }
    }

    @Test(arguments: Language.allCases)
    func everyLanguageHasNegationsAndLeadIns(language: Language) {
        #expect(!language.rules.negationWords.isEmpty)
        #expect(!language.rules.leadIns.isEmpty)
    }

    /// Auxiliaries that start statements ("do the dishes", "zijn auto") don't make a question alone.
    @Test func ambiguousAuxiliariesAreNotQuestionWords() {
        #expect(!Language.english.rules.questionWords.contains("do"))
        #expect(!Language.english.rules.questionWords.contains("can"))
        #expect(!Language.dutch.rules.questionWords.contains("zijn"))
        #expect(Language.english.rules.ambiguousQuestionWords.isSuperset(of: ["do", "can"]))
    }

    /// Every language can tell an indirect question ("tell me what…", "whether").
    @Test(arguments: Language.allCases)
    func everyLanguageHasIndirectQuestionWords(language: Language) {
        #expect(!language.rules.indirectQuestionWords.isEmpty)
        #expect(LanguageRules.merged([.english, language]).indirectQuestionWords
            .isSuperset(of: language.rules.indirectQuestionWords))
    }

    @Test func selfCorrectionsStartWithANegation() {
        for language in Language.allCases {
            for phrase in language.rules.selfCorrections {
                #expect(language.rules.negationWords.contains(phrase[0]), "\(phrase) in \(language)")
            }
        }
        #expect(LanguageRules.default.selfCorrections.contains(["no", "wait"]))
    }

    /// Every language can tell an indirect question's lead-in ("tell me", "berätta") and a
    /// self-correction ("I mean", "jag menar").
    @Test(arguments: Language.allCases)
    func everyLanguageHasQuestionLeadInsAndCorrectionMarkers(language: Language) {
        let rules = language.rules
        #expect(!rules.indirectQuestionLeadIns.isEmpty)
        #expect(!rules.correctionMarkers.isEmpty)
        #expect(rules.indirectQuestionLeadIns.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0 == $0.lowercased() } })
        let merged = LanguageRules.merged([.english, language])
        #expect(rules.indirectQuestionLeadIns.allSatisfy(merged.indirectQuestionLeadIns.contains))
        #expect(rules.correctionMarkers.allSatisfy(merged.correctionMarkers.contains))
        #expect(rules.postverbalNegations.isSubset(of: rules.negationWords))
        #expect(!rules.subjectPronouns.isEmpty && rules.subjectPronouns.allSatisfy { $0 == $0.lowercased() })
        #expect(rules.subjectPronouns.isSubset(of: merged.subjectPronouns))
    }
}
