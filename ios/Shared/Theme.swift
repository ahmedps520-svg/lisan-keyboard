import SwiftUI
import UIKit

/// The three surfaces of a physical key: its face (slightly lighter at the top), the side you see below it, and its legend.
struct CapColors: Equatable {
    let top: UIColor
    let bottom: UIColor
    let side: UIColor
    let legend: UIColor
}

/// What the keys are made of. The area behind the keys is always iOS's own, so the keyboard
/// meets the system bar below it without a seam.
struct KeyMaterial: Identifiable, Equatable {
    let id: String
    let name: String
    let key: CapColors
    /// Shift, delete, numbers and return.
    let modifier: CapColors
    /// The one key that finishes a message, and anything switched on.
    let accent: CapColors
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    convenience init(light: UInt32, dark: UInt32) {
        self.init { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) }
    }
}

extension CapColors {
    init(_ top: UInt32, _ bottom: UInt32, side: UInt32, legend: UInt32) {
        self.init(top: UIColor(hex: top), bottom: UIColor(hex: bottom), side: UIColor(hex: side), legend: UIColor(hex: legend))
    }

    static let signal = CapColors(0xF9572C, 0xEC4116, side: 0x962708, legend: 0xFFFFFF)
}

enum Materials {
    /// Follows the light or dark look of the app you're typing in.
    static let system: KeyMaterial = {
        let cap = CapColors(top: UIColor(light: 0xFFFFFF, dark: 0x4D4D4F), bottom: UIColor(light: 0xF8F8F9, dark: 0x424244),
                            side: UIColor(light: 0xA9ACB3, dark: 0x111112), legend: UIColor(light: 0x0E0E10, dark: 0xFFFFFF))
        return KeyMaterial(id: "system", name: "iPhone", key: cap, modifier: cap, accent: .signal)
    }()

    static let office = KeyMaterial(id: "office", name: "Office 1991",
        key: CapColors(0xEFE9DA, 0xE2DBC8, side: 0x9C9379, legend: 0x26231D),
        modifier: CapColors(0xC2B9A1, 0xB4AB91, side: 0x776E55, legend: 0x26231D),
        accent: CapColors(0xCB4024, 0xB9341A, side: 0x741C0A, legend: 0xFFF6EC))

    static let oud = KeyMaterial(id: "oud", name: "Oud",
        key: CapColors(0x65402C, 0x513020, side: 0x1F0F07, legend: 0xF8E9D4),
        modifier: CapColors(0x43281A, 0x361E12, side: 0x150904, legend: 0xF8E9D4),
        accent: CapColors(0xE9B057, 0xD99A3B, side: 0x7E5415, legend: 0x2A1708))

    static let redSea = KeyMaterial(id: "redsea", name: "Red Sea",
        key: CapColors(0x23677A, 0x195265, side: 0x07232D, legend: 0xEDF8F7),
        modifier: CapColors(0x164656, 0x103948, side: 0x051920, legend: 0xEDF8F7),
        accent: CapColors(0xFF8767, 0xF66E4B, side: 0x9A3418, legend: 0x2B0E05))

    static let signal = KeyMaterial(id: "signal", name: "Signal",
        key: CapColors(0x35363A, 0x292A2D, side: 0x0B0B0C, legend: 0xF5F5F2),
        modifier: .signal,
        accent: CapColors(0xF5F5F2, 0xE4E4E0, side: 0x8D8D88, legend: 0x1A1A1C))

    static let all = [system, office, oud, redSea, signal]

    static func with(id: String) -> KeyMaterial { all.first { $0.id == id } ?? system }
}

/// A button that is a physical key: it stands proud of the surface, travels when pressed and springs back.
/// A selected key stays down, like the station buttons on an old radio.
struct CapStyle: ButtonStyle {
    let colors: CapColors
    var selected = false
    var depth: CGFloat = 3
    var radius: CGFloat = 9

    func makeBody(configuration: Configuration) -> some View {
        Cap(colors: colors, down: configuration.isPressed || selected, held: configuration.isPressed, depth: depth, radius: radius) {
            configuration.label
        }
    }
}

struct Cap<Label: View>: View {
    let colors: CapColors
    var down = false
    var held = false
    var depth: CGFloat = 3
    var radius: CGFloat = 9
    @ViewBuilder let label: Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        label
            .foregroundStyle(Color(colors.legend))
            .background {
                shape.fill(LinearGradient(colors: [Color(colors.top), Color(colors.bottom)], startPoint: .top, endPoint: .bottom))
                    .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 0.75))
            }
            .offset(y: down ? depth - 0.5 : 0)
            .background { shape.fill(Color(colors.side)).offset(y: depth) }
            .padding(.bottom, depth)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
            .animation(held || reduceMotion ? .easeOut(duration: 0.05) : .spring(response: 0.3, dampingFraction: 0.48), value: down)
    }
}
