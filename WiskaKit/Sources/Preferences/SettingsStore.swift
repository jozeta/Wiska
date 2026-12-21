import Core
import Foundation
import Observation

/// User settings, persisted in UserDefaults. Unknown or corrupt stored values fall back to defaults.
@MainActor @Observable
public final class SettingsStore {
    private enum Key {
        static let engine = "engine"
        static let engineMode = "engineMode"
        static let highlight = "highlight"
        static let languageMode = "languageMode"
        static let primaryLanguage = "primaryLanguage"
        static let toggleLanguage = "toggleLanguage"
        static let lastDetectedLanguage = "lastDetectedLanguage"
        static let languages = "languages"
        static let secondaryLanguage = "secondaryLanguage"
        static let cleanupLevel = "cleanupLevel"
        static let historyRetention = "historyRetention"
        static let onboardingCompleted = "onboardingCompleted"
        static let fnKeyConfirmed = "fnKeyConfirmed"
        static let firstDictationDone = "firstDictationDone"
        static let handsFreeSilence = "handsFreeSilence"
        static let livePreview = "livePreview"
        static let learnFromCorrections = "learnFromCorrections"
        static let outputMode = "outputMode"
        static let pasteLastShortcut = "pasteLastShortcut"
        static let pasteRawShortcut = "pasteRawShortcut"
        static let lowerVolumeWhileDictating = "lowerVolumeWhileDictating"
        static let languageModel = "languageModel"
        static let fixGrammar = "fixGrammar"
        static let useKBWhisper = "useKBWhisper"
        static let modelUpdateInterval = "modelUpdateInterval"
        static let modelIdleMinutes = "modelIdleMinutes"
        static let lastModelUpdateCheck = "lastModelUpdateCheck"
        static let lastGemmaUpdateCheck = "lastGemmaUpdateCheck"
        static let lastKBWhisperUpdateCheck = "lastKBWhisperUpdateCheck"
        static let categoryStyles = "categoryStyles"
        static let appCategories = "appCategories"
        static let recentApps = "recentApps"
        static let dictationTheme = "dictationTheme"
        static let orbSize = "orbSize"
        static let clippySize = "clippySize"
        static let clippyFollowsPointer = "clippyFollowsPointer"
        static let orbWindowBehavior = "orbWindowBehavior"
        static let clippyWindowBehavior = "clippyWindowBehavior"
        static let orbOrigin = "orbOrigin"
        static let clippyOrigin = "clippyOrigin"
    }

    @ObservationIgnored private let defaults: UserDefaults

    public var engine: SpeechEngine { didSet { defaults.set(engine.rawValue, forKey: Key.engine) } }
    public var engineMode: EngineMode {
        didSet {
            defaults.set(engineMode.rawValue, forKey: Key.engineMode)
            // First switch to Per language: start every language from the engine in use now, and
            // save them, so a later "Same for all" change can't move them.
            if engineMode == .perLanguage {
                for language in Language.allCases where languageEngines[language] == nil {
                    setEngine(engine, for: language)
                }
            }
        }
    }
    /// Engines chosen per language (Per language mode). Missing entries use `engine`.
    public private(set) var languageEngines: [Language: SpeechEngine]

    /// `englishEngine` / `swedishEngine` are the keys earlier versions used, so choices carry over.
    private static func engineKey(_ language: Language) -> String { "\(language.rawValue)Engine" }

    public func setEngine(_ engine: SpeechEngine, for language: Language) {
        languageEngines[language] = engine
        defaults.set(engine.rawValue, forKey: Self.engineKey(language))
    }

    /// The engine a language uses in the current mode.
    public func engine(for language: Language) -> SpeechEngine {
        guard engineMode == .perLanguage else { return engine }
        return languageEngines[language] ?? engine
    }

    /// True when any language is set to Parakeet (so it should be loaded).
    public var usesParakeet: Bool {
        enabledLanguages.contains { engine(for: $0) == .parakeet }
    }
    public var languageMode: LanguageMode { didSet { defaults.set(languageMode.rawValue, forKey: Key.languageMode) } }
    /// Apple reserves speech models for at most 5 locales per app.
    public static let maxLanguages = 5

    private var storedLanguages: [Language]
    private var storedPrimary: Language
    private var storedSecondary: Language?
    private var storedToggle: Language
    private var storedLastDetected: Language

    /// The ticked languages, in display order: 1 to `maxLanguages` of them. Other sets are ignored.
    public var enabledLanguages: [Language] {
        get { storedLanguages }
        set {
            let ordered = Language.allCases.filter(newValue.contains)
            guard (1...Self.maxLanguages).contains(ordered.count) else { return }
            storedLanguages = ordered
            defaults.set(ordered.map(\.rawValue), forKey: Key.languages)
        }
    }

    /// A language that isn't ticked reads as the first ticked one.
    private func ticked(_ language: Language) -> Language {
        storedLanguages.contains(language) ? language : storedLanguages[0]
    }

    public var primaryLanguage: Language {
        get { ticked(storedPrimary) }
        set { storedPrimary = newValue; defaults.set(newValue.rawValue, forKey: Key.primaryLanguage) }
    }

    /// fn+⇧ language in Per-language hotkeys mode: ticked and never the primary (when possible).
    public var secondaryLanguage: Language {
        get {
            let primary = primaryLanguage
            if let stored = storedSecondary, stored != primary, storedLanguages.contains(stored) { return stored }
            return storedLanguages.first { $0 != primary } ?? primary
        }
        set { storedSecondary = newValue; defaults.set(newValue.rawValue, forKey: Key.secondaryLanguage) }
    }

    public var toggleLanguage: Language {
        get { ticked(storedToggle) }
        set { storedToggle = newValue; defaults.set(newValue.rawValue, forKey: Key.toggleLanguage) }
    }

    public var lastDetectedLanguage: Language {
        get { ticked(storedLastDetected) }
        set { storedLastDetected = newValue; defaults.set(newValue.rawValue, forKey: Key.lastDetectedLanguage) }
    }

    public var highlight: Highlight { didSet { defaults.set(highlight.rawValue, forKey: Key.highlight) } }

    // MARK: Dictation appearance

    public var dictationTheme: DictationTheme {
        didSet { defaults.set(dictationTheme.rawValue, forKey: Key.dictationTheme) }
    }
    /// The orb size slider's range (its whole footprint, glow included).
    public static let orbSizeRange: ClosedRange<Double> = 120...480
    /// The Clippy size slider's range (his height).
    public static let clippySizeRange: ClosedRange<Double> = 80...240
    public static let defaultOrbSize: Double = 140
    public static let defaultClippySize: Double = 128
    /// The orb's whole footprint in points, glow included.
    public var orbSize: Double {
        didSet {
            let clamped = Self.clampedSize(orbSize, in: Self.orbSizeRange, fallback: Self.defaultOrbSize)
            if clamped != orbSize { orbSize = clamped; return }
            defaults.set(orbSize, forKey: Key.orbSize)
        }
    }
    /// Clippy's height in points.
    public var clippySize: Double {
        didSet {
            let clamped = Self.clampedSize(clippySize, in: Self.clippySizeRange, fallback: Self.defaultClippySize)
            if clamped != clippySize { clippySize = clamped; return }
            defaults.set(clippySize, forKey: Key.clippySize)
        }
    }
    /// Clippy's eyes follow the mouse pointer.
    public var clippyFollowsPointer: Bool {
        didSet { defaults.set(clippyFollowsPointer, forKey: Key.clippyFollowsPointer) }
    }
    public var orbWindowBehavior: FloatingWindowBehavior {
        didSet { defaults.set(orbWindowBehavior.rawValue, forKey: Key.orbWindowBehavior) }
    }
    public var clippyWindowBehavior: FloatingWindowBehavior {
        didSet { defaults.set(clippyWindowBehavior.rawValue, forKey: Key.clippyWindowBehavior) }
    }
    /// Where the user dragged the orb (window origin, global screen coordinates); nil = default spot.
    public var orbOrigin: CGPoint? { didSet { Self.write(orbOrigin, defaults, Key.orbOrigin) } }
    public var clippyOrigin: CGPoint? { didSet { Self.write(clippyOrigin, defaults, Key.clippyOrigin) } }

    static func clampedSize(_ size: Double, in range: ClosedRange<Double>, fallback: Double) -> Double {
        size.isFinite ? min(max(size, range.lowerBound), range.upperBound) : fallback
    }

    private static func write(_ point: CGPoint?, _ defaults: UserDefaults, _ key: String) {
        defaults.set(point.map { [Double($0.x), Double($0.y)] }, forKey: key)
    }

    private static func readPoint(_ defaults: UserDefaults, _ key: String) -> CGPoint? {
        guard let pair = defaults.array(forKey: key) as? [Double], pair.count == 2,
              pair.allSatisfy(\.isFinite) else { return nil }
        return CGPoint(x: pair[0], y: pair[1])
    }

    public var cleanupLevel: CleanupLevel { didSet { defaults.set(cleanupLevel.rawValue, forKey: Key.cleanupLevel) } }

    public var historyRetention: HistoryRetention {
        didSet { defaults.set(historyRetention.rawValue, forKey: Key.historyRetention) }
    }

    public static let handsFreeSilenceChoices: [TimeInterval] = [0, 10, 30, 60, 120]
    /// Seconds of silence after which a hands-free dictation finishes; 0 = never.
    public var handsFreeSilence: TimeInterval {
        didSet { defaults.set(handsFreeSilence, forKey: Key.handsFreeSilence) }
    }
    /// Show the words as they're heard, under the waveform in the notch.
    public var livePreview: Bool { didSet { defaults.set(livePreview, forKey: Key.livePreview) } }
    /// After a paste, notice words the user fixes and suggest them for the dictionary.
    public var learnFromCorrections: Bool {
        didSet { defaults.set(learnFromCorrections, forKey: Key.learnFromCorrections) }
    }
    /// Paste the finished text into the app, or only copy it.
    public var outputMode: OutputMode { didSet { defaults.set(outputMode.rawValue, forKey: Key.outputMode) } }
    /// Pastes the last dictation again, in any app.
    public var pasteLastShortcut: PasteLastShortcut {
        didSet { defaults.set(pasteLastShortcut.rawValue, forKey: Key.pasteLastShortcut) }
    }
    /// Turns the Mac's sound down while listening, and back up after.
    public var lowerVolumeWhileDictating: Bool {
        didSet { defaults.set(lowerVolumeWhileDictating, forKey: Key.lowerVolumeWhileDictating) }
    }
    /// Swaps the last pasted dictation for the words as spoken, in any app.
    public var pasteRawShortcut: PasteRawShortcut {
        didSet { defaults.set(pasteRawShortcut.rawValue, forKey: Key.pasteRawShortcut) }
    }

    public var languageModel: LanguageModelChoice {
        didSet { defaults.set(languageModel.rawValue, forKey: Key.languageModel) }
    }
    /// Light and Polished also fix grammar mistakes.
    public var fixGrammar: Bool { didSet { defaults.set(fixGrammar, forKey: Key.fixGrammar) } }
    /// Swedish dictations are re-transcribed by KB-Whisper (when downloaded).
    public var useKBWhisper: Bool { didSet { defaults.set(useKBWhisper, forKey: Key.useKBWhisper) } }

    public static let modelUpdateIntervals = [0, 1, 7, 30]
    public static let modelIdleChoices = [5, 10, 30, 60, 0]
    /// Minutes a downloaded model (Gemma, KB-Whisper) stays in memory unused; 0 = until Wiska quits.
    public var modelIdleMinutes: Int {
        didSet { defaults.set(modelIdleMinutes, forKey: Key.modelIdleMinutes) }
    }
    /// The idle limit for the model runtimes; nil keeps them until Wiska quits.
    public var modelIdleLimit: Duration? {
        modelIdleMinutes > 0 ? .seconds(modelIdleMinutes * 60) : nil
    }
    /// Days between automatic checks for a newer Parakeet model; 0 = never.
    public var modelUpdateInterval: Int {
        didSet { defaults.set(modelUpdateInterval, forKey: Key.modelUpdateInterval) }
    }
    public var lastModelUpdateCheck: Date? {
        didSet { defaults.set(lastModelUpdateCheck, forKey: Key.lastModelUpdateCheck) }
    }
    /// When Gemma was last checked for a newer version (same interval as Parakeet).
    public var lastGemmaUpdateCheck: Date? {
        didSet { defaults.set(lastGemmaUpdateCheck, forKey: Key.lastGemmaUpdateCheck) }
    }
    public var lastKBWhisperUpdateCheck: Date? {
        didSet { defaults.set(lastKBWhisperUpdateCheck, forKey: Key.lastKBWhisperUpdateCheck) }
    }

    /// Parakeet was removed: every choice of it goes back to Apple.
    public func stopUsingParakeet() {
        if engine == .parakeet { engine = .apple }
        for language in Language.allCases where engine(for: language) == .parakeet {
            setEngine(.apple, for: language)
        }
    }

    /// Styles the user picked per app category; missing ones use the category's default.
    public private(set) var categoryStyles: [AppCategory: WritingStyle]

    public func style(for category: AppCategory) -> WritingStyle {
        categoryStyles[category] ?? category.defaultStyle ?? .formal
    }

    public func setStyle(_ style: WritingStyle, for category: AppCategory) {
        categoryStyles[category] = style
        defaults.set(Dictionary(uniqueKeysWithValues: categoryStyles.map { ($0.key.rawValue, $0.value.rawValue) }),
                     forKey: Key.categoryStyles)
    }

    /// The user's own app → category choices (bundle ID → category); they win over the built-in list.
    public private(set) var appCategories: [String: AppCategory]

    public func setCategory(_ category: AppCategory?, for bundleID: String) {
        appCategories[bundleID] = category
        saveAppCategories()
    }

    public func resetAppCategories() {
        appCategories = [:]
        saveAppCategories()
    }

    private func saveAppCategories() {
        defaults.set(appCategories.mapValues(\.rawValue), forKey: Key.appCategories)
    }

    public static let maxRecentApps = 12
    /// Apps recently dictated into (bundle IDs, most recent first), for Settings → Cleanup.
    public private(set) var recentApps: [String]

    public func noteRecentApp(_ bundleID: String) {
        recentApps = Array(([bundleID] + recentApps.filter { $0 != bundleID }).prefix(Self.maxRecentApps))
        defaults.set(recentApps, forKey: Key.recentApps)
    }

    public var onboardingCompleted: Bool { didSet { defaults.set(onboardingCompleted, forKey: Key.onboardingCompleted) } }
    public var fnKeyConfirmed: Bool { didSet { defaults.set(fnKeyConfirmed, forKey: Key.fnKeyConfirmed) } }
    public var firstDictationDone: Bool { didSet { defaults.set(firstDictationDone, forKey: Key.firstDictationDone) } }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let engine = Self.read(defaults, Key.engine, SpeechEngine.apple)
        self.engine = engine
        engineMode = Self.read(defaults, Key.engineMode, EngineMode.same)
        languageEngines = Dictionary(uniqueKeysWithValues: Language.allCases.compactMap { language in
            defaults.string(forKey: Self.engineKey(language)).flatMap(SpeechEngine.init(rawValue:)).map { (language, $0) }
        })
        languageMode = Self.read(defaults, Key.languageMode, LanguageMode.autoDetect)
        let stored = (defaults.stringArray(forKey: Key.languages) ?? []).compactMap(Language.init(rawValue:))
        let ticked = Language.allCases.filter(stored.contains)
        storedLanguages = (1...Self.maxLanguages).contains(ticked.count) ? ticked : [.english, .swedish]
        storedPrimary = Self.read(defaults, Key.primaryLanguage, Language.english)
        storedSecondary = defaults.string(forKey: Key.secondaryLanguage).flatMap(Language.init(rawValue:))
        storedToggle = Self.read(defaults, Key.toggleLanguage, Language.english)
        storedLastDetected = Self.read(defaults, Key.lastDetectedLanguage, Language.english)
        cleanupLevel = Self.read(defaults, Key.cleanupLevel, CleanupLevel.polished)
        highlight = Self.read(defaults, Key.highlight, Highlight.aurora)
        historyRetention = Self.read(defaults, Key.historyRetention, HistoryRetention.week)
        onboardingCompleted = defaults.bool(forKey: Key.onboardingCompleted)
        fnKeyConfirmed = defaults.bool(forKey: Key.fnKeyConfirmed)
        firstDictationDone = defaults.bool(forKey: Key.firstDictationDone)
        handsFreeSilence = defaults.object(forKey: Key.handsFreeSilence) as? TimeInterval ?? 30
        livePreview = defaults.object(forKey: Key.livePreview) as? Bool ?? true
        learnFromCorrections = defaults.object(forKey: Key.learnFromCorrections) as? Bool ?? true
        outputMode = Self.read(defaults, Key.outputMode, OutputMode.insert)
        pasteLastShortcut = Self.read(defaults, Key.pasteLastShortcut, PasteLastShortcut.controlOptionV)
        pasteRawShortcut = Self.read(defaults, Key.pasteRawShortcut, PasteRawShortcut.controlOptionR)
        lowerVolumeWhileDictating = defaults.bool(forKey: Key.lowerVolumeWhileDictating)
        languageModel = Self.read(defaults, Key.languageModel, LanguageModelChoice.apple)
        fixGrammar = defaults.object(forKey: Key.fixGrammar) as? Bool ?? true
        useKBWhisper = defaults.object(forKey: Key.useKBWhisper) as? Bool ?? false
        modelUpdateInterval = defaults.object(forKey: Key.modelUpdateInterval) as? Int ?? 7
        let idle = defaults.object(forKey: Key.modelIdleMinutes) as? Int ?? 10
        modelIdleMinutes = Self.modelIdleChoices.contains(idle) ? idle : 10
        lastModelUpdateCheck = defaults.object(forKey: Key.lastModelUpdateCheck) as? Date
        lastGemmaUpdateCheck = defaults.object(forKey: Key.lastGemmaUpdateCheck) as? Date
        lastKBWhisperUpdateCheck = defaults.object(forKey: Key.lastKBWhisperUpdateCheck) as? Date
        let storedStyles = defaults.dictionary(forKey: Key.categoryStyles) as? [String: String] ?? [:]
        categoryStyles = Dictionary(uniqueKeysWithValues: storedStyles.compactMap { key, value in
            guard let category = AppCategory(rawValue: key), let style = WritingStyle(rawValue: value) else { return nil }
            return (category, style)
        })
        let storedApps = defaults.dictionary(forKey: Key.appCategories) as? [String: String] ?? [:]
        appCategories = storedApps.compactMapValues(AppCategory.init(rawValue:))
        dictationTheme = Self.read(defaults, Key.dictationTheme, DictationTheme.notchDropdown)
        orbSize = Self.clampedSize(defaults.object(forKey: Key.orbSize) as? Double ?? Self.defaultOrbSize,
                                   in: Self.orbSizeRange, fallback: Self.defaultOrbSize)
        clippySize = Self.clampedSize(defaults.object(forKey: Key.clippySize) as? Double ?? Self.defaultClippySize,
                                      in: Self.clippySizeRange, fallback: Self.defaultClippySize)
        clippyFollowsPointer = defaults.object(forKey: Key.clippyFollowsPointer) as? Bool ?? false
        orbWindowBehavior = Self.read(defaults, Key.orbWindowBehavior, FloatingWindowBehavior.alwaysOnTop)
        clippyWindowBehavior = Self.read(defaults, Key.clippyWindowBehavior, FloatingWindowBehavior.alwaysOnTop)
        orbOrigin = Self.readPoint(defaults, Key.orbOrigin)
        clippyOrigin = Self.readPoint(defaults, Key.clippyOrigin)
        recentApps = Array((defaults.stringArray(forKey: Key.recentApps) ?? []).prefix(Self.maxRecentApps))
    }

    private static func read<T: RawRepresentable>(
        _ defaults: UserDefaults, _ key: String, _ fallback: T
    ) -> T where T.RawValue == String {
        guard let raw = defaults.string(forKey: key) else { return fallback }
        return T(rawValue: raw) ?? fallback
    }
}
