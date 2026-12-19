import SwiftUI

@main
struct LisanApp: App {
    @StateObject private var settings = LisanSettings.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .preferredColorScheme(.dark)
                .tint(Brand.violet)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        if settings.onboarded {
            HomeView()
        } else {
            OnboardingView()
        }
    }
}

enum Brand {
    static let violet = Color(hex: 0x7C6CFF)
    static let cyan = Color(hex: 0x3FD0FF)
    static let pink = Color(hex: 0xFF6FB5)
    static let ink = Color(hex: 0x0A0A0F)
    static let gradient = LinearGradient(colors: [violet, cyan], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let warm = LinearGradient(colors: [violet, pink], startPoint: .topLeading, endPoint: .bottomTrailing)
}

/// Soft moving light behind every screen.
struct AuroraBackground: View {
    @State private var phase = false

    var body: some View {
        ZStack {
            Brand.ink
            Circle().fill(Brand.violet.opacity(0.45)).frame(width: 380).blur(radius: 120)
                .offset(x: phase ? -120 : -60, y: phase ? -320 : -260)
            Circle().fill(Brand.cyan.opacity(0.28)).frame(width: 320).blur(radius: 120)
                .offset(x: phase ? 150 : 110, y: phase ? -120 : -60)
            Circle().fill(Brand.pink.opacity(0.18)).frame(width: 300).blur(radius: 130)
                .offset(x: phase ? -60 : 40, y: phase ? 380 : 320)
        }
        .ignoresSafeArea()
        .onAppear {
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { phase = true }
        }
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
            )
    }
}

struct SectionTitle: View {
    let text: String
    let symbol: String

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.6))
            .textCase(.uppercase)
    }
}

struct PrimaryButton: View {
    let title: String
    let symbol: String?
    let action: () -> Void

    init(_ title: String, symbol: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(Capsule().fill(Brand.gradient))
            .shadow(color: Brand.violet.opacity(0.45), radius: 18, y: 8)
        }
        .buttonStyle(.plain)
    }
}

enum SystemSettings {
    /// Opens Lisan's page in the Settings app, where Keyboards → Lisan and Allow Full Access live.
    static func open() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}
