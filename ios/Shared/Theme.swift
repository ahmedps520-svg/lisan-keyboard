import SwiftUI

struct KeyboardTheme: Identifiable, Hashable {
    let id: String
    let name: String
    let background: [Color]
    let key: Color
    let specialKey: Color
    let keyText: Color
    let accent: Color
    let accent2: Color
    let barText: Color
    let isDark: Bool

    var backgroundGradient: LinearGradient {
        LinearGradient(colors: background, startPoint: .top, endPoint: .bottom)
    }
    var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, accent2], startPoint: .leading, endPoint: .trailing)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

enum Themes {
    static let midnight = KeyboardTheme(
        id: "midnight", name: "Midnight",
        background: [Color(hex: 0x14141C), Color(hex: 0x0B0B10)],
        key: Color(hex: 0x2A2A36), specialKey: Color(hex: 0x1D1D27), keyText: .white,
        accent: Color(hex: 0x7C6CFF), accent2: Color(hex: 0x3FD0FF), barText: .white, isDark: true)

    static let pearl = KeyboardTheme(
        id: "pearl", name: "Pearl",
        background: [Color(hex: 0xF2F2F7), Color(hex: 0xE3E4EA)],
        key: .white, specialKey: Color(hex: 0xC9CBD3), keyText: Color(hex: 0x111114),
        accent: Color(hex: 0x5B4BFF), accent2: Color(hex: 0x0A84FF), barText: Color(hex: 0x111114), isDark: false)

    static let desert = KeyboardTheme(
        id: "desert", name: "Desert Gold",
        background: [Color(hex: 0x231A12), Color(hex: 0x140E09)],
        key: Color(hex: 0x3A2C1F), specialKey: Color(hex: 0x2A2017), keyText: Color(hex: 0xFFF4E2),
        accent: Color(hex: 0xE9B65C), accent2: Color(hex: 0xF4D9A0), barText: Color(hex: 0xFFF4E2), isDark: true)

    static let ocean = KeyboardTheme(
        id: "ocean", name: "Ocean",
        background: [Color(hex: 0x0A2233), Color(hex: 0x06131E)],
        key: Color(hex: 0x163A52), specialKey: Color(hex: 0x0F2A3D), keyText: Color(hex: 0xE8F7FF),
        accent: Color(hex: 0x2EE6C9), accent2: Color(hex: 0x38A7FF), barText: Color(hex: 0xE8F7FF), isDark: true)

    static let rose = KeyboardTheme(
        id: "rose", name: "Rose",
        background: [Color(hex: 0xFFF0F3), Color(hex: 0xF9DDE4)],
        key: .white, specialKey: Color(hex: 0xF1C6D2), keyText: Color(hex: 0x3A1522),
        accent: Color(hex: 0xE8457A), accent2: Color(hex: 0xFF8FA3), barText: Color(hex: 0x3A1522), isDark: false)

    static let graphite = KeyboardTheme(
        id: "graphite", name: "Graphite",
        background: [Color(hex: 0x2B2D31), Color(hex: 0x1E1F22)],
        key: Color(hex: 0x45474D), specialKey: Color(hex: 0x34363B), keyText: .white,
        accent: Color(hex: 0xFFFFFF), accent2: Color(hex: 0xA1A1AA), barText: .white, isDark: true)

    static let emerald = KeyboardTheme(
        id: "emerald", name: "Emerald",
        background: [Color(hex: 0x0D1F17), Color(hex: 0x07130E)],
        key: Color(hex: 0x1B3A2C), specialKey: Color(hex: 0x132B20), keyText: Color(hex: 0xE9FFF4),
        accent: Color(hex: 0x34D399), accent2: Color(hex: 0xA7F3D0), barText: Color(hex: 0xE9FFF4), isDark: true)

    static let all: [KeyboardTheme] = [midnight, pearl, desert, ocean, rose, graphite, emerald]

    static func with(id: String) -> KeyboardTheme { all.first { $0.id == id } ?? midnight }
}
