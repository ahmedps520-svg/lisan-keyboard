import Foundation

enum KeyLayer: Hashable { case letters, numbers, symbols }
enum ShiftState { case off, on, locked }

enum KeyAction: Hashable {
    case char(String)
    case shift
    case delete
    case deleteWord
    case space
    case returnKey
    case layer(KeyLayer)
    case emoji
    case globe
}

/// One key. Widths are in units: 1 is a letter key, and a row is 10 units wide (11 for Arabic and Cyrillic letters).
struct KeyDef: Hashable {
    let action: KeyAction
    var width: CGFloat = 1
    /// Empty space before the key.
    var before: CGFloat = 0
    /// Letters offered when the key is held.
    var alternates: [String] = []
}

enum KeyLayouts {
    // MARK: Rows

    /// Always listed from the left edge of the screen to the right, whatever direction the language is written in.
    static func rows(layout: KeyLayout, layer: KeyLayer, globe: Bool) -> [[KeyDef]] {
        letterRows(layout: layout, layer: layer) + [bottomRow(layout: layout, layer: layer, globe: globe)]
    }

    static func units(layout: KeyLayout, layer: KeyLayer) -> CGFloat {
        layer == .letters && layout != .latin ? 11 : 10
    }

    private static func letterRows(layout: KeyLayout, layer: KeyLayer) -> [[KeyDef]] {
        switch (layer, layout) {
        case (.letters, .latin):
            return [
                keys("q w e r t y u i o p"),
                keys("a s d f g h j k l", before: 0.5),
                [KeyDef(action: .shift, width: 1.3)] + keys("z x c v b n m", before: 0.2)
                    + [KeyDef(action: .delete, width: 1.3, before: 0.2)],
            ]
        case (.letters, .arabic):
            // The same positions as Apple's Arabic keyboard.
            return [
                keys("ض ص ث ق ف غ ع ه خ ح ج"),
                keys("ش س ي ب ل ا ت ن م ك ة"),
                keys("ء ظ ط ذ د ز ر و ى") + [KeyDef(action: .delete, width: 1.4, before: 0.6)],
            ]
        case (.letters, .cyrillic):
            return [
                keys("й ц у к е н г ш щ з х"),
                keys("ф ы в а п р о л д ж э"),
                [KeyDef(action: .shift)] + keys("я ч с м и т ь б ю") + [KeyDef(action: .delete)],
            ]
        case (.numbers, .arabic):
            return [keys("١ ٢ ٣ ٤ ٥ ٦ ٧ ٨ ٩ ٠"), keys("- / : ؛ ( ) ﷼ & @ \""), punctuation(". ، ؟ ! '", other: .symbols)]
        case (.numbers, _):
            return [keys("1 2 3 4 5 6 7 8 9 0"), keys("- / : ; ( ) $ & @ \""), punctuation(". , ? ! '", other: .symbols)]
        case (.symbols, .arabic):
            return [keys("[ ] { } # % ^ * + ="), keys("_ \\ | ~ « » $ € £ •"), punctuation(". ، ؟ ! '", other: .numbers)]
        case (.symbols, _):
            return [keys("[ ] { } # % ^ * + ="), keys("_ \\ | ~ < > € £ ¥ •"), punctuation(". , ? ! '", other: .numbers)]
        }
    }

    private static func punctuation(_ s: String, other: KeyLayer) -> [KeyDef] {
        [KeyDef(action: .layer(other), width: 1.3)] + keys(s, width: 1.4, before: 0.2)
            + [KeyDef(action: .delete, width: 1.3, before: 0.2)]
    }

    private static func bottomRow(layout: KeyLayout, layer: KeyLayer, globe: Bool) -> [KeyDef] {
        let total = units(layout: layout, layer: layer)
        let side: CGFloat = total == 11 ? 1.375 : 1.25
        var left = [KeyDef(action: .layer(layer == .letters ? .numbers : .letters), width: side)]
        if globe { left.append(KeyDef(action: .globe, width: side)) }
        left.append(KeyDef(action: .emoji, width: side))
        var right = [KeyDef(action: .returnKey, width: side * 2)]
        if layout == .arabic, layer == .letters {
            right.insert(KeyDef(action: .char("\u{064B}"), width: side, alternates: tashkeel), at: 0)
        }
        let used = (left + right).reduce(0) { $0 + $1.width }
        return left + [KeyDef(action: .space, width: total - used)] + right
    }

    private static func keys(_ s: String, width: CGFloat = 1, before: CGFloat = 0) -> [KeyDef] {
        s.split(separator: " ").enumerated().map { i, c in
            KeyDef(action: .char(String(c)), width: width, before: i == 0 ? before : 0, alternates: alternates[String(c)] ?? [])
        }
    }

    // MARK: Letters behind a held key

    private static let tashkeel = ["\u{064C}", "\u{064D}", "\u{064E}", "\u{064F}", "\u{0650}", "\u{0651}", "\u{0652}", "\u{0670}", "ـ"]

    private static let alternates: [String: [String]] = [
        // Latin
        "a": ["à", "á", "â", "ä", "ã", "å", "æ"], "e": ["è", "é", "ê", "ë", "ę"],
        "i": ["ì", "í", "î", "ï", "ı"], "o": ["ò", "ó", "ô", "ö", "õ", "ø", "œ"],
        "u": ["ù", "ú", "û", "ü"], "c": ["ç", "ć", "č"], "n": ["ñ", "ń"], "s": ["ß", "ś", "š", "ş"],
        "g": ["ğ"], "z": ["ż", "ź", "ž"], "l": ["ł"], "y": ["ÿ", "ý"],
        // Arabic, with the extra Persian and Urdu letters
        "ا": ["أ", "إ", "آ", "ٱ"], "ي": ["ئ", "ی", "ے"], "ى": ["ئ"], "و": ["ؤ", "ۆ"], "ء": ["أ", "إ", "ؤ", "ئ"],
        "ل": ["لا", "لأ", "لإ", "لآ"], "ه": ["ھ", "ہ"], "ك": ["ک", "گ"], "ب": ["پ"], "ج": ["چ"], "ز": ["ژ"],
        "ف": ["ڤ"], "ت": ["ٹ"], "د": ["ڈ"], "ر": ["ڑ"], "ن": ["ں"],
        // Cyrillic
        "е": ["ё", "є"], "и": ["і", "ї"], "ы": ["і"], "г": ["ґ"], "ь": ["ъ"],
        // Digits and punctuation
        "1": ["١"], "2": ["٢"], "3": ["٣"], "4": ["٤"], "5": ["٥"], "6": ["٦"], "7": ["٧"], "8": ["٨"], "9": ["٩"], "0": ["٠", "°"],
        "١": ["1"], "٢": ["2"], "٣": ["3"], "٤": ["4"], "٥": ["5"], "٦": ["6"], "٧": ["7"], "٨": ["8"], "٩": ["9"], "٠": ["0"],
        ",": ["،"], "?": ["؟", "¿"], ";": ["؛"], "!": ["¡"], "-": ["–", "—"], "$": ["﷼", "€", "£"],
        "،": [","], "؟": ["?"], "؛": [";"], "﷼": ["$", "€", "£"],
    ]

    // MARK: What a key shows

    /// True for scripts with upper and lower case.
    static func hasCase(_ layout: KeyLayout) -> Bool { layout != .arabic }

    /// Marks that sit on another letter are shown on a dotted circle, as Apple does.
    static func legend(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.properties.generalCategory == .nonspacingMark else { return s }
        return "\u{25CC}" + s
    }

    static func layerTitle(_ layer: KeyLayer, layout: KeyLayout) -> String {
        switch (layer, layout) {
        case (.letters, .arabic): return "أ ب ج"
        case (.letters, .cyrillic): return "АБВ"
        case (.letters, .latin): return "ABC"
        case (.numbers, .arabic): return "١٢٣"
        case (.numbers, _): return "123"
        case (.symbols, _): return "#+="
        }
    }
}

// MARK: - Deleting text

extension Unicode.Scalar {
    /// iOS deletes Arabic, Hebrew and Indic marks one at a time ("ً" goes before the letter it sits on).
    fileprivate var isDeletedAlone: Bool { (0x0530..<0x1950).contains(value) }
}

extension StringProtocol {
    /// How many presses of delete remove this text from a text field.
    var deletePresses: Int {
        reduce(0) { total, c in total + 1 + c.unicodeScalars.dropFirst().filter(\.isDeletedAlone).count }
    }
}

extension String {
    /// Removes what one press of delete would.
    mutating func pressDelete() {
        guard let last else { return }
        if last.unicodeScalars.count > 1, let scalar = unicodeScalars.last, scalar.isDeletedAlone {
            unicodeScalars.removeLast()
        } else {
            removeLast()
        }
    }

    /// The last word with the spaces after it.
    var lastWord: Substring {
        let end = lastIndex(where: { !$0.isWhitespace }) ?? startIndex
        let start = self[..<end].lastIndex(where: \.isWhitespace).map(index(after:)) ?? startIndex
        return self[start...]
    }
}
