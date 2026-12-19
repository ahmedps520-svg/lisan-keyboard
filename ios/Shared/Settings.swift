import Foundation
import SwiftUI

enum AppGroup {
    static let id = "group.site.mamar.lisan"

    /// Shared between the app and the keyboard. iOS only lets the keyboard read it when Full Access is on;
    /// without it the keyboard keeps its own copy of the settings.
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

/// Everything the user can change. The app and the keyboard both read and write it.
final class LisanSettings: ObservableObject {
    static let shared = LisanSettings()

    private enum K {
        static let input = "inputLanguage", output = "outputLanguage", tone = "tone", theme = "theme"
        static let mode = "insertMode", engine = "engine", haptics = "haptics", sound = "keySound"
        static let autoCap = "autoCapitalize", showOriginal = "showOriginal", translateOn = "translateOn"
        static let recents = "recentPairs", onboarded = "onboarded", fullAccessSeen = "keyboardFullAccessSeen"
        static let keyboardSeen = "keyboardLastSeen", doubleSpace = "doubleSpacePeriod"
    }

    private let store: UserDefaults
    private let mirror: UserDefaults?

    @Published var inputCode: String { didSet { save(inputCode, K.input) } }
    @Published var outputCode: String { didSet { save(outputCode, K.output) } }
    @Published var tone: Tone { didSet { save(tone.rawValue, K.tone) } }
    @Published var themeID: String { didSet { save(themeID, K.theme) } }
    @Published var insertMode: InsertMode { didSet { save(insertMode.rawValue, K.mode) } }
    @Published var engine: EngineChoice { didSet { save(engine.rawValue, K.engine) } }
    @Published var haptics: Bool { didSet { save(haptics, K.haptics) } }
    @Published var keySound: Bool { didSet { save(keySound, K.sound) } }
    @Published var autoCapitalize: Bool { didSet { save(autoCapitalize, K.autoCap) } }
    @Published var doubleSpacePeriod: Bool { didSet { save(doubleSpacePeriod, K.doubleSpace) } }
    @Published var showOriginal: Bool { didSet { save(showOriginal, K.showOriginal) } }
    @Published var translateOn: Bool { didSet { save(translateOn, K.translateOn) } }
    @Published var recentPairs: [String] { didSet { save(recentPairs, K.recents) } }
    @Published var onboarded: Bool { didSet { save(onboarded, K.onboarded) } }

    init(store: UserDefaults = AppGroup.defaults, mirror: UserDefaults? = nil) {
        self.store = store
        self.mirror = mirror
        func s(_ k: String) -> String? { store.string(forKey: k) ?? mirror?.string(forKey: k) }
        func b(_ k: String, _ d: Bool) -> Bool {
            if store.object(forKey: k) != nil { return store.bool(forKey: k) }
            if let m = mirror, m.object(forKey: k) != nil { return m.bool(forKey: k) }
            return d
        }
        inputCode = s(K.input) ?? "en"
        outputCode = s(K.output) ?? "ar"
        tone = Tone(rawValue: s(K.tone) ?? "") ?? .natural
        themeID = s(K.theme) ?? Themes.midnight.id
        insertMode = InsertMode(rawValue: s(K.mode) ?? "") ?? .live
        engine = EngineChoice(rawValue: s(K.engine) ?? "") ?? .smart
        haptics = b(K.haptics, true)
        keySound = b(K.sound, false)
        autoCapitalize = b(K.autoCap, true)
        doubleSpacePeriod = b(K.doubleSpace, true)
        showOriginal = b(K.showOriginal, true)
        translateOn = b(K.translateOn, true)
        recentPairs = (store.stringArray(forKey: K.recents) ?? mirror?.stringArray(forKey: K.recents)) ?? []
        onboarded = b(K.onboarded, false)
    }

    private func save(_ value: Any, _ key: String) {
        store.set(value, forKey: key)
        mirror?.set(value, forKey: key)
    }

    // MARK: Derived

    var input: Language { Languages.with(code: inputCode).flatMap { $0.canType ? $0 : nil } ?? Languages.english }
    var output: Language { Languages.with(code: outputCode) ?? Languages.arabic }
    var theme: KeyboardTheme { Themes.with(id: themeID) }

    /// Swaps the two languages. If the output language can't be typed on this keyboard, it can't become the input.
    func swap() {
        let newInput = output
        guard newInput.canType else { return }
        let oldInput = inputCode
        inputCode = newInput.code
        outputCode = oldInput
        rememberPair()
    }

    var canSwap: Bool { output.canType }

    func rememberPair() {
        let pair = "\(inputCode)>\(outputCode)"
        var list = recentPairs.filter { $0 != pair }
        list.insert(pair, at: 0)
        recentPairs = Array(list.prefix(6))
    }

    var recentLanguagePairs: [(Language, Language)] {
        recentPairs.compactMap { pair in
            let parts = pair.split(separator: ">").map(String.init)
            guard parts.count == 2, let a = Languages.with(code: parts[0]), let b = Languages.with(code: parts[1]) else { return nil }
            return (a, b)
        }
    }

    // MARK: Keyboard health (written by the keyboard, read by the app)

    func markKeyboardSeen(fullAccess: Bool) {
        store.set(Date().timeIntervalSince1970, forKey: K.keyboardSeen)
        store.set(fullAccess, forKey: K.fullAccessSeen)
    }

    var keyboardEverOpened: Bool { store.double(forKey: K.keyboardSeen) > 0 }
    var keyboardHasFullAccess: Bool { store.bool(forKey: K.fullAccessSeen) }
}
