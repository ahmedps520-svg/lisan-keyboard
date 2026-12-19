import SwiftUI
#if canImport(Translation)
import Translation
#endif

// MARK: - Offline languages (Apple's on-device translation)

@available(iOS 18.0, *)
struct OfflineLanguagesView: View {
    @EnvironmentObject var settings: LisanSettings
    @State private var statuses: [String: String] = [:]
    @State private var configuration: TranslationSession.Configuration?

    private var pairs: [(Language, Language)] {
        [(settings.input, settings.output), (settings.output, settings.input)]
    }

    var body: some View {
        List {
            Section {
                Text("Apple can translate on your iPhone without internet. Lisan uses it when you're offline, when Full Access is off, or when you pick On-device only. It needs iOS 26 inside the keyboard.")
                    .font(.system(size: 14, design: .rounded)).foregroundStyle(.secondary)
            }
            Section("Your languages") {
                ForEach(Array(pairs.enumerated()), id: \.offset) { _, pair in
                    let key = "\(pair.0.code)>\(pair.1.code)"
                    HStack {
                        Text("\(pair.0.flag) \(pair.0.name) → \(pair.1.flag) \(pair.1.name)")
                            .font(.system(size: 15, weight: .medium, design: .rounded))
                        Spacer()
                        switch statuses[key] ?? "" {
                        case "installed":
                            Label("Ready", systemImage: "checkmark.circle.fill").labelStyle(.titleAndIcon).foregroundStyle(.green)
                        case "supported":
                            Button("Download") { download(pair.0, pair.1) }.buttonStyle(.borderedProminent)
                        case "unsupported":
                            Text("Online only").foregroundStyle(.secondary)
                        default:
                            ProgressView()
                        }
                    }
                }
            }
        }
        .font(.system(size: 15, design: .rounded))
        .navigationTitle("Offline languages")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Brand.ink)
        .task(id: "\(settings.inputCode)>\(settings.outputCode)") { await refresh() }
        .translationTask(configuration) { session in
            do { try await session.prepareTranslation() } catch {}
            await refresh()
        }
    }

    private func download(_ a: Language, _ b: Language) {
        guard let s = a.appleCode, let t = b.appleCode else { return }
        configuration = TranslationSession.Configuration(source: Locale.Language(identifier: s), target: Locale.Language(identifier: t))
    }

    private func refresh() async {
        let availability = LanguageAvailability()
        for (a, b) in pairs {
            let key = "\(a.code)>\(b.code)"
            guard let s = a.appleCode, let t = b.appleCode, s != t else {
                statuses[key] = "unsupported"
                continue
            }
            let status = await availability.status(from: Locale.Language(identifier: s), to: Locale.Language(identifier: t))
            switch status {
            case .installed: statuses[key] = "installed"
            case .supported: statuses[key] = "supported"
            case .unsupported: statuses[key] = "unsupported"
            @unknown default: statuses[key] = "unsupported"
            }
        }
    }
}

// MARK: - Privacy

struct PrivacyView: View {
    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    InfoBlock(symbol: "key.horizontal", title: "Why Lisan asks for Full Access",
                              text: "iOS keeps keyboards offline unless you turn on Full Access. Lisan needs it for one thing: sending the words you type with Lisan to its translation server and getting the translation back. Full Access also lets Lisan copy, read copied messages, and give haptic feedback.")
                    InfoBlock(symbol: "paperplane", title: "What is sent",
                              text: "Only the text you type while translation is on, plus the two languages and the tone you picked. Nothing you type with translation off, and nothing from other keyboards, ever leaves your iPhone.")
                    InfoBlock(symbol: "trash.slash", title: "What is kept",
                              text: "Nothing. The server translates the text and forgets it. Lisan has no accounts, no analytics and no ads. The translation is made by an AI model from Anthropic, which processes the text only to return the translation.")
                    InfoBlock(symbol: "lock.iphone", title: "Secure fields",
                              text: "iOS always switches to the system keyboard for passwords and card numbers, so Lisan never sees them.")
                    InfoBlock(symbol: "wifi.slash", title: "Without Full Access",
                              text: "Lisan still works as a normal keyboard, and can still translate with Apple's offline translation on iOS 26 when the languages are downloaded.")
                }
                .padding(18)
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct HowToView: View {
    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    InfoBlock(symbol: "character.bubble.fill", title: "Type and it translates",
                              text: "Type normally. The bar above the keys shows what you typed and its translation. In Live mode the translation goes straight into your message and keeps improving as you type.")
                    InfoBlock(symbol: "checkmark.circle", title: "Finish a message",
                              text: "Tap the round button on the right of the bar, or press return, to keep the translation and start a new message. Tap the small language badge to use your own words instead.")
                    InfoBlock(symbol: "arrow.left.arrow.right", title: "Switch languages",
                              text: "Tap the language badges at the top to change them, or the arrows to swap. Your recent pairs stay one tap away.")
                    InfoBlock(symbol: "text.viewfinder", title: "Read their reply",
                              text: "Copy a message someone sent you, then tap the reader button on the top right of the keyboard. Lisan translates it into your language.")
                    InfoBlock(symbol: "theatermasks", title: "Change the tone",
                              text: "Tap the tone button to make your message casual, formal, professional, playful and more.")
                    InfoBlock(symbol: "character.cursor.ibeam", title: "Move the cursor",
                              text: "With translation off, slide your finger along the space bar to move the cursor. Hold a letter for accents and extra letters like أ إ آ.")
                    InfoBlock(symbol: "power", title: "Turn translation off",
                              text: "Tap the round Lisan button on the top left to type straight into the message without translating.")
                }
                .padding(18)
            }
        }
        .navigationTitle("How to use Lisan")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}

struct InfoBlock: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        GlassCard {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Brand.gradient)
                Text(title).font(.system(size: 17, weight: .bold, design: .rounded))
            }
            Text(text).font(.system(size: 15, design: .rounded)).foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
    }
}
