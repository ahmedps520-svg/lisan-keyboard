import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var settings: LisanSettings
    @State private var page = 0

    var body: some View {
        NavigationStack {
        ZStack {
            AuroraBackground()
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    WelcomePage().tag(0)
                    PairPage().tag(1)
                    SetupPage().tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .always))

                PrimaryButton(page < 2 ? "Continue" : "I've turned it on", symbol: page < 2 ? nil : "checkmark") {
                    if page < 2 {
                        withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) { page += 1 }
                    } else {
                        settings.rememberPair()
                        withAnimation { settings.onboarded = true }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)

                if page == 2 {
                    Button("Do this later") { withAnimation { settings.onboarded = true } }
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, 12)
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        }
    }
}

private struct WelcomePage: View {
    @State private var showArabic = false

    var body: some View {
        VStack(spacing: 28) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .fill(Brand.gradient)
                    .frame(width: 120, height: 120)
                    .shadow(color: Brand.violet.opacity(0.6), radius: 40, y: 12)
                Image(systemName: "character.bubble.fill")
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(.white)
            }
            VStack(spacing: 10) {
                Text("Lisan")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                Text("Type in your language.\nSend in theirs.")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
            }
            VStack(spacing: 10) {
                BubbleRow(text: "On my way, see you in 10 😊", leading: true)
                BubbleRow(text: showArabic ? "في الطريق، أشوفك بعد ١٠ دقايق 😊" : "…", leading: false)
                    .environment(\.layoutDirection, .rightToLeft)
                    .animation(.easeOut(duration: 0.6), value: showArabic)
            }
            .padding(.horizontal, 28)
            Spacer()
            Spacer()
        }
        .foregroundStyle(.white)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { showArabic = true } }
    }
}

private struct BubbleRow: View {
    let text: String
    let leading: Bool

    var body: some View {
        HStack {
            if !leading { Spacer(minLength: 40) }
            Text(text)
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(leading ? AnyShapeStyle(Color.white.opacity(0.12)) : AnyShapeStyle(Brand.gradient))
                )
            if leading { Spacer(minLength: 40) }
        }
    }
}

private struct PairPage: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("Pick your languages")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            Text("You can change them any time from the keyboard itself.")
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.65))
            LanguagePairCard()
            ToneStrip()
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .foregroundStyle(.white)
    }
}

private struct SetupPage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()
            Text("Turn on the keyboard")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            SetupSteps()
            Spacer()
            Spacer()
        }
        .padding(.horizontal, 24)
        .foregroundStyle(.white)
    }
}

struct SetupSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            StepRow(number: 1, title: "Open Settings", detail: "Tap the button below. It opens Lisan's page in Settings.")
            StepRow(number: 2, title: "Keyboards → turn on Lisan", detail: "Then turn on Allow Full Access so Lisan can reach the AI translator.")
            StepRow(number: 3, title: "Switch to Lisan", detail: "In any app, hold the 🌐 globe key and pick Lisan.")
            Button { SystemSettings.open() } label: {
                Label("Open Settings", systemImage: "gear")
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18).frame(height: 44)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            Text("Full Access lets the keyboard use the internet. Lisan sends only the words you type with Lisan, to translate them, and never keeps them.")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

struct StepRow: View {
    let number: Int
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .frame(width: 30, height: 30)
                .background(Circle().fill(Brand.gradient))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 17, weight: .semibold, design: .rounded))
                Text(detail).font(.system(size: 14, weight: .regular, design: .rounded)).foregroundStyle(.white.opacity(0.65))
            }
        }
    }
}
