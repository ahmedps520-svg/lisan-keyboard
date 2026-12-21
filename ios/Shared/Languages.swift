import Foundation

/// Which set of keys the keyboard shows when the user types in a language.
enum KeyLayout: String, Codable, Hashable {
    case latin      // QWERTY with accents on long-press
    case arabic     // Arabic letters (also used for Persian and Urdu, with extra letters on long-press)
    case cyrillic   // ЙЦУКЕН
}

struct Language: Identifiable, Hashable, Codable {
    /// Stable id, also used as the Apple language code where `appleCode` is nil.
    let code: String
    /// Name in English, sent to the translator.
    let name: String
    /// Name written in the language itself, shown in the pickers.
    let native: String
    let rtl: Bool
    /// Code for Apple's on-device translation, nil when Apple doesn't offer the language.
    let appleCode: String?
    /// Keys to type this language with; nil means it can be translated into but not typed on this keyboard.
    let layout: KeyLayout?
    /// Extra hint for the translator, e.g. which dialect to write.
    let hint: String?

    var id: String { code }
    var canType: Bool { layout != nil }
    /// Short badge shown on the language pills ("EN", "AR", "SA").
    var badge: String {
        switch code {
        case "ar-SA": return "SA"
        case "ar-EG": return "EG"
        case "zh-Hans": return "ZH"
        case "pt-BR": return "PT"
        default: return String(code.prefix(2)).uppercased()
        }
    }
}

enum Languages {
    static let all: [Language] = [
        .init(code: "en", name: "English", native: "English", rtl: false, appleCode: "en", layout: .latin, hint: nil),
        .init(code: "ar", name: "Arabic", native: "العربية", rtl: true, appleCode: "ar", layout: .arabic,
              hint: "Modern Standard Arabic, natural and fluent, not stiff."),
        .init(code: "ar-SA", name: "Saudi Arabic", native: "العربية السعودية", rtl: true, appleCode: "ar", layout: .arabic,
              hint: "Everyday Saudi (Hijazi/Najdi) dialect as people text in Jeddah and Riyadh, in Arabic script."),
        .init(code: "ar-EG", name: "Egyptian Arabic", native: "العربية المصرية", rtl: true, appleCode: "ar", layout: .arabic,
              hint: "Everyday Egyptian colloquial Arabic as people text in Cairo, in Arabic script."),
        .init(code: "fr", name: "French", native: "Français", rtl: false, appleCode: "fr", layout: .latin, hint: nil),
        .init(code: "es", name: "Spanish", native: "Español", rtl: false, appleCode: "es", layout: .latin, hint: nil),
        .init(code: "de", name: "German", native: "Deutsch", rtl: false, appleCode: "de", layout: .latin, hint: nil),
        .init(code: "it", name: "Italian", native: "Italiano", rtl: false, appleCode: "it", layout: .latin, hint: nil),
        .init(code: "pt-BR", name: "Portuguese (Brazil)", native: "Português", rtl: false, appleCode: "pt-BR", layout: .latin, hint: nil),
        .init(code: "tr", name: "Turkish", native: "Türkçe", rtl: false, appleCode: "tr", layout: .latin, hint: nil),
        .init(code: "nl", name: "Dutch", native: "Nederlands", rtl: false, appleCode: "nl", layout: .latin, hint: nil),
        .init(code: "pl", name: "Polish", native: "Polski", rtl: false, appleCode: "pl", layout: .latin, hint: nil),
        .init(code: "id", name: "Indonesian", native: "Bahasa Indonesia", rtl: false, appleCode: "id", layout: .latin, hint: nil),
        .init(code: "ms", name: "Malay", native: "Bahasa Melayu", rtl: false, appleCode: nil, layout: .latin, hint: nil),
        .init(code: "tl", name: "Filipino (Tagalog)", native: "Filipino", rtl: false, appleCode: nil, layout: .latin, hint: nil),
        .init(code: "sw", name: "Swahili", native: "Kiswahili", rtl: false, appleCode: nil, layout: .latin, hint: nil),
        .init(code: "vi", name: "Vietnamese", native: "Tiếng Việt", rtl: false, appleCode: "vi", layout: .latin, hint: nil),
        .init(code: "fa", name: "Persian", native: "فارسی", rtl: true, appleCode: nil, layout: .arabic, hint: nil),
        .init(code: "ur", name: "Urdu", native: "اردو", rtl: true, appleCode: nil, layout: .arabic, hint: nil),
        .init(code: "ru", name: "Russian", native: "Русский", rtl: false, appleCode: "ru", layout: .cyrillic, hint: nil),
        .init(code: "uk", name: "Ukrainian", native: "Українська", rtl: false, appleCode: "uk", layout: .cyrillic, hint: nil),
        .init(code: "hi", name: "Hindi", native: "हिन्दी", rtl: false, appleCode: "hi", layout: nil, hint: nil),
        .init(code: "bn", name: "Bengali", native: "বাংলা", rtl: false, appleCode: nil, layout: nil, hint: nil),
        .init(code: "zh-Hans", name: "Chinese (Simplified)", native: "简体中文", rtl: false, appleCode: "zh-Hans", layout: nil, hint: nil),
        .init(code: "ja", name: "Japanese", native: "日本語", rtl: false, appleCode: "ja", layout: nil, hint: nil),
        .init(code: "ko", name: "Korean", native: "한국어", rtl: false, appleCode: "ko", layout: nil, hint: nil),
        .init(code: "th", name: "Thai", native: "ไทย", rtl: false, appleCode: "th", layout: nil, hint: nil),
        .init(code: "el", name: "Greek", native: "Ελληνικά", rtl: false, appleCode: nil, layout: nil, hint: nil),
        .init(code: "he", name: "Hebrew", native: "עברית", rtl: true, appleCode: nil, layout: nil, hint: nil),
    ]

    static let typeable: [Language] = all.filter(\.canType)

    static func with(code: String) -> Language? { all.first { $0.code == code } }

    static let english = with(code: "en")!
    static let arabic = with(code: "ar")!
}
