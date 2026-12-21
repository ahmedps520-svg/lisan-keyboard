import Foundation
import SwiftUI

enum AppGroup {
    static let id = "group.site.mamar.lisan"

    /// Shared between the app and the keyboard. iOS only lets the keyboard read it when Full Access is on;
    /// without it the keyboard keeps its own copy of the settings.
    static let defaults = UserDefaults(suiteName: id) ?? .standard
}

/// Everything the user can change. The app and the keyboard both read and write it.
final class LisanSettings: ObservableObject {
    static let shared = LisanSettings()

    private enum K {
        static let input = "inputLanguage", output = "outputLanguage", tone = "tone", material = "theme"
        static let mode = "insertMode", engine = "engine", haptics = "haptics", sound = "keySound"
        static let autoCap = "autoCapitalize", showOriginal = "showOriginal", translateOn = "translateOn"
        static let recents = "recentPairs", onboarded = "onboarded", fullAccessSeen = "keyboardFullAccessSeen"
        static let keyboardSeen = "keyboardLastSeen", doubleSpace = "doubleSpacePeriod"
    }

    private let store: UserDefaults
    private let mirror: UserDefaults?

    @Published var inputCode = "en" { didSet { save(inputCode, K.input) } }
    @Published var outputCode = "ar" { didSet { save(outputCode, K.output) } }
    @Published var tone = Tone.natural { didSet { save(tone.rawValue, K.tone) } }
    @Published var materialID = Materials.system.id { didSet { save(materialID, K.material) } }
    @Published var insertMode = InsertMode.live { didSet { save(insertMode.rawValue, K.mode) } }
    @Published var engine = EngineChoice.smart { didSet { save(engine.rawValue, K.engine) } }
    @Published var haptics = true { didSet { save(haptics, K.haptics) } }
    @Published var keySound = false { didSet { save(keySound, K.sound) } }
    @Published var autoCapitalize = true { didSet { save(autoCapitalize, K.autoCap) } }
    @Published var doubleSpacePeriod = true { didSet { save(doubleSpacePeriod, K.doubleSpace) } }
    @Published var showOriginal = true { didSet { save(showOriginal, K.showOriginal) } }
    @Published var translateOn = true { didSet { save(translateOn, K.translateOn) } }
    @Published var recentPairs: [String] = [] { didSet { save(recentPairs, K.recents) } }
    @Published var onboarded = false { didSet { save(onboarded, K.onboarded) } }

    init(store: UserDefaults = AppGroup.defaults, mirror: UserDefaults? = nil) {
        self.store = store
        self.mirror = mirror
        reload()
    }

    /// Picks up what the app or the keyboard changed since this side last looked.
    func reload() {
        read(\.inputCode, K.input) { $0 as? String }
        read(\.outputCode, K.output) { $0 as? String }
        read(\.tone, K.tone) { ($0 as? String).flatMap(Tone.init) }
        read(\.materialID, K.material) { $0 as? String }
        read(\.insertMode, K.mode) { ($0 as? String).flatMap(InsertMode.init) }
        read(\.engine, K.engine) { ($0 as? String).flatMap(EngineChoice.init) }
        read(\.haptics, K.haptics) { $0 as? Bool }
        read(\.keySound, K.sound) { $0 as? Bool }
        read(\.autoCapitalize, K.autoCap) { $0 as? Bool }
        read(\.doubleSpacePeriod, K.doubleSpace) { $0 as? Bool }
        read(\.showOriginal, K.showOriginal) { $0 as? Bool }
        read(\.translateOn, K.translateOn) { $0 as? Bool }
        read(\.recentPairs, K.recents) { $0 as? [String] }
        read(\.onboarded, K.onboarded) { $0 as? Bool }
    }

    private func read<T: Equatable>(_ path: ReferenceWritableKeyPath<LisanSettings, T>, _ key: String, _ decode: (Any) -> T?) {
        guard let raw = store.object(forKey: key) ?? mirror?.object(forKey: key), let value = decode(raw),
              value != self[keyPath: path] else { return }
        self[keyPath: path] = value
    }

    private func save(_ value: Any, _ key: String) {
        store.set(value, forKey: key)
        mirror?.set(value, forKey: key)
    }

    // MARK: Derived

    var input: Language { Languages.with(code: inputCode).flatMap { $0.canType ? $0 : nil } ?? Languages.english }
    var output: Language { Languages.with(code: outputCode) ?? Languages.arabic }
    var material: KeyMaterial { Materials.with(id: materialID) }

    /// If the output language can't be typed on this keyboard, it can't become the input.
    var canSwap: Bool { output.canType }

    func swap() {
        guard canSwap else { return }
        (inputCode, outputCode) = (outputCode, inputCode)
        rememberPair()
    }

    /// Choosing the language that's already on the other side swaps the two.
    func choose(_ language: Language, asInput: Bool) {
        let other = asInput ? outputCode : inputCode
        if language.code == other, canSwap {
            swap()
            return
        }
        if asInput { inputCode = language.code } else if language.code != inputCode { outputCode = language.code }
        rememberPair()
    }

    func rememberPair() {
        let pair = "\(inputCode)>\(outputCode)"
        recentPairs = Array(([pair] + recentPairs.filter { $0 != pair }).prefix(6))
    }

    var recentLanguagePairs: [(Language, Language)] {
        recentPairs.compactMap { pair in
            let parts = pair.split(separator: ">").map(String.init)
            guard parts.count == 2, let a = Languages.with(code: parts[0]), let b = Languages.with(code: parts[1]), a.canType else { return nil }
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
