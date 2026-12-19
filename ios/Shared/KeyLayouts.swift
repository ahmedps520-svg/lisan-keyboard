import Foundation

enum KeyLayer: Hashable { case letters, numbers, symbols }

enum KeyAction: Hashable {
    case char(String)
    case shift
    case delete
    case space
    case returnKey
    case layer(KeyLayer)
    case globe
}

struct KeyDef: Hashable, Identifiable {
    let id: String
    let action: KeyAction
    /// Width in key units (1 = a normal letter key).
    let width: CGFloat
    let alternates: [String]

    init(_ action: KeyAction, width: CGFloat = 1, alternates: [String] = [], id: String? = nil) {
        self.action = action
        self.width = width
        self.alternates = alternates
        switch action {
        case .char(let c): self.id = id ?? "c:\(c)"
        default: self.id = id ?? "\(action)"
        }
    }

    var isSpecial: Bool {
        if case .char = action { return false }
        if case .space = action { return false }
        return true
    }
}

enum KeyLayouts {
    static let latinAlternates: [String: [String]] = [
        "a": ["à", "á", "â", "ä", "ã", "å", "æ"], "e": ["è", "é", "ê", "ë", "ę"],
        "i": ["ì", "í", "î", "ï", "ı"], "o": ["ò", "ó", "ô", "ö", "õ", "ø", "œ"],
        "u": ["ù", "ú", "û", "ü"], "c": ["ç", "ć", "č"], "n": ["ñ", "ń"], "s": ["ß", "ś", "š", "ş"],
        "g": ["ğ"], "z": ["ż", "ź", "ž"], "l": ["ł"], "y": ["ÿ", "ý"],
    ]

    static let arabicAlternates: [String: [String]] = [
        "ا": ["أ", "إ", "آ", "ٱ"], "ي": ["ئ", "ی", "ے"], "ء": ["ئ", "أ", "إ", "ؤ"], "ه": ["ة", "ھ", "ہ"],
        "ك": ["ک", "گ"], "ب": ["پ"], "ج": ["چ"], "ز": ["ژ"], "ف": ["ڤ"], "ت": ["ٹ"], "د": ["ڈ"],
        "ر": ["ڑ"], "ن": ["ں"], "ى": ["ئ", "ی"], "و": ["ۆ"],
    ]

    static let cyrillicAlternates: [String: [String]] = [
        "е": ["ё", "є"], "и": ["і", "ї"], "ы": ["і"], "г": ["ґ"], "ь": ["ъ"],
    ]

    static let digitAlternates: [String: [String]] = [
        "1": ["١", "¹"], "2": ["٢", "²"], "3": ["٣", "³"], "4": ["٤"], "5": ["٥"],
        "6": ["٦"], "7": ["٧"], "8": ["٨"], "9": ["٩"], "0": ["٠", "°"],
        ",": ["،"], "?": ["؟", "¿"], ";": ["؛"], "!": ["¡"], "-": ["–", "—"], "$": ["﷼", "€", "£"],
    ]

    private static func chars(_ s: String, alternates: [String: [String]], width: CGFloat = 1) -> [KeyDef] {
        s.split(separator: " ").map { c in
            let ch = String(c)
            return KeyDef(.char(ch), width: width, alternates: alternates[ch] ?? [])
        }
    }

    /// Rows of keys (without the bottom row) for a layout and layer.
    static func rows(layout: KeyLayout, layer: KeyLayer) -> [[KeyDef]] {
        switch layer {
        case .numbers:
            return [
                chars("1 2 3 4 5 6 7 8 9 0", alternates: digitAlternates),
                chars("- / : ; ( ) $ & @ \"", alternates: digitAlternates),
                [KeyDef(.layer(.symbols), width: 1.45)] + chars(". , ? ! '", alternates: digitAlternates, width: 1.4)
                    + [KeyDef(.delete, width: 1.45)],
            ]
        case .symbols:
            return [
                chars("[ ] { } # % ^ * + =", alternates: [:]),
                chars("_ \\ | ~ < > € £ ¥ •", alternates: [:]),
                [KeyDef(.layer(.numbers), width: 1.45)] + chars(". , ? ! '", alternates: digitAlternates, width: 1.4)
                    + [KeyDef(.delete, width: 1.45)],
            ]
        case .letters:
            switch layout {
            case .latin:
                return [
                    chars("q w e r t y u i o p", alternates: latinAlternates),
                    chars("a s d f g h j k l", alternates: latinAlternates),
                    [KeyDef(.shift, width: 1.4)] + chars("z x c v b n m", alternates: latinAlternates)
                        + [KeyDef(.delete, width: 1.4)],
                ]
            case .arabic:
                return [
                    chars("ض ص ث ق ف غ ع ه خ ح ج", alternates: arabicAlternates),
                    chars("ش س ي ب ل ا ت ن م ك ط", alternates: arabicAlternates),
                    chars("ذ ء ؤ ر ى ة و ز ظ د", alternates: arabicAlternates) + [KeyDef(.delete, width: 1.0)],
                ]
            case .cyrillic:
                return [
                    chars("й ц у к е н г ш щ з х", alternates: cyrillicAlternates),
                    chars("ф ы в а п р о л д ж э", alternates: cyrillicAlternates),
                    [KeyDef(.shift, width: 1.0)] + chars("я ч с м и т ь б ю", alternates: cyrillicAlternates)
                        + [KeyDef(.delete, width: 1.0)],
                ]
            }
        }
    }

    /// The number of key units across the widest row, used to size every key the same.
    static func unitsPerRow(layout: KeyLayout, layer: KeyLayer) -> CGFloat {
        let all = rows(layout: layout, layer: layer)
        return all.map { $0.reduce(0) { $0 + $1.width } }.max() ?? 10
    }

    /// True for scripts with upper and lower case.
    static func hasCase(_ layout: KeyLayout) -> Bool { layout != .arabic }
}
