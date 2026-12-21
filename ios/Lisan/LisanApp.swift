import SwiftUI

@main
struct LisanApp: App {
    @StateObject private var settings = LisanSettings.shared
    @StateObject private var passes = PassStore.shared
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG
        Demo.prepare()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.onboarded { DeckView() } else { WelcomeView() }
            }
            .environmentObject(settings)
            .environmentObject(passes)
            .environmentObject(store)
            .tint(Paint.signal)
        }
        .onChange(of: phase) { _, new in
            guard new == .active else { return }
            settings.reload()
            passes.reload()
            Task { await store.refreshPass() }
        }
    }
}

// MARK: - The look of the app: a keyboard's body, with real keys on it

enum Paint {
    static let signal = Color(CapColors.signal.bottom)
    /// The body everything sits on.
    static let body = Color(UIColor(light: 0xDADBDD, dark: 0x1D1D1F))
    /// A display sunk into the body.
    static let well = Color(UIColor(light: 0xEFEFED, dark: 0x101011))
    static let ink = Color(UIColor(light: 0x17171A, dark: 0xF2F2EF))
    static let faint = Color(UIColor(light: 0x5E6066, dark: 0x9B9CA1))
    static let line = Color(UIColor(light: 0xC6C7CA, dark: 0x2C2C2F))
}

extension CapColors {
    /// The app's own keys: white by day, charcoal by night.
    static let plain = CapColors(top: UIColor(light: 0xFCFCFA, dark: 0x3B3B3E), bottom: UIColor(light: 0xF1F1EE, dark: 0x303033),
                                 side: UIColor(light: 0x9EA0A6, dark: 0x0C0C0D), legend: UIColor(light: 0x17171A, dark: 0xF2F2EF))
}

/// A display set into the body, with the shade its edge would throw.
struct Well<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content.background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Paint.well.shadow(.inner(color: .black.opacity(0.28), radius: 4, y: 2)))
        }
    }
}

/// A full-width key for the main action on a screen.
struct WideKey: View {
    let title: String
    var colors = CapColors.signal
    var busy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(busy ? 0 : 1)
                if busy { ProgressView().tint(Color(colors.legend)) }
            }
            .font(.headline)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 54)
        }
        .buttonStyle(CapStyle(colors: colors, depth: 5, radius: 13))
        .disabled(busy)
    }
}

enum SystemSettings {
    /// Opens Lisan's page in the Settings app, where Keyboards and Full Access are.
    @MainActor static func open() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// Whether Lisan is switched on in the iPhone's keyboard list.
    static var keyboardIsOn: Bool {
        (UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []).contains("site.mamar.lisan.keyboard")
    }
}

#if DEBUG
/// Sets the app up for automated screenshots: `-demo <screen>`. Not part of released builds.
enum Demo {
    static var screen: String? { UserDefaults.standard.string(forKey: "demo") }

    @MainActor static func prepare() {
        guard let screen else { return }
        Samples.start(pass: ["welcome", "paywall", "locked"].contains(screen) ? nil : Samples.pass)
        LisanSettings.shared.onboarded = screen != "welcome"
        LisanSettings.shared.outputCode = "ar-SA"
        LisanSettings.shared.tone = .casual
    }
}
#endif
