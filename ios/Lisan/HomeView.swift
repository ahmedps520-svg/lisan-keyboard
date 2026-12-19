import SwiftUI

struct HomeView: View {
    @EnvironmentObject var settings: LisanSettings
    @Environment(\.scenePhase) private var scenePhase
    @State private var refresh = 0

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        header
                        StatusCard().id(refresh)
                        GlassCard {
                            SectionTitle(text: "Languages", symbol: "globe")
                            LanguagePairCard()
                        }
                        GlassCard {
                            SectionTitle(text: "Tone", symbol: "theatermasks")
                            ToneStrip()
                        }
                        NavigationLink { TryItView() } label: { TryItCard() }
                            .buttonStyle(.plain)
                        GlassCard {
                            SectionTitle(text: "Keyboard look", symbol: "paintpalette")
                            ThemeCarousel()
                        }
                        TypingCard()
                        EngineCard()
                        GlassCard {
                            NavigationLink { PrivacyView() } label: {
                                RowLink(symbol: "lock.shield", title: "Privacy and Full Access", detail: "What Lisan sends, and what it never keeps")
                            }
                            Divider().overlay(Color.white.opacity(0.08))
                            NavigationLink { HowToView() } label: {
                                RowLink(symbol: "questionmark.circle", title: "How to use Lisan", detail: "Live translation, reading messages, shortcuts")
                            }
                        }
                        Text("Lisan \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · Made in Jeddah")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.35))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh += 1 }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Lisan")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(Brand.gradient)
                Text("Type in your language. Send in theirs.")
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.65))
            }
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Brand.gradient).frame(width: 52, height: 52)
                Image(systemName: "character.bubble.fill").font(.system(size: 24, weight: .semibold)).foregroundStyle(.white)
            }
            .shadow(color: Brand.violet.opacity(0.5), radius: 16, y: 6)
        }
        .padding(.top, 12)
    }
}

struct RowLink: View {
    let symbol: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Brand.gradient)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                Text(detail).font(.system(size: 13, weight: .regular, design: .rounded)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.35))
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Status

private struct StatusCard: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        GlassCard {
            if settings.keyboardEverOpened && settings.keyboardHasFullAccess {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 28)).foregroundStyle(Color.green)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Keyboard ready").font(.system(size: 18, weight: .bold, design: .rounded))
                        Text("Full Access is on. Hold 🌐 in any app and pick Lisan.")
                            .font(.system(size: 14, design: .rounded)).foregroundStyle(.white.opacity(0.65))
                    }
                }
            } else {
                SectionTitle(text: "Set up", symbol: "keyboard.badge.ellipsis")
                SetupSteps()
            }
        }
    }
}

// MARK: - Languages

struct LanguagePairCard: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        HStack(spacing: 10) {
            NavigationLink { LanguageListView(choosingInput: true) } label: {
                LanguageTile(label: "I type in", language: settings.input)
            }
            .buttonStyle(.plain)
            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { settings.swap() }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Brand.gradient))
                    .opacity(settings.canSwap ? 1 : 0.35)
            }
            .buttonStyle(.plain)
            .disabled(!settings.canSwap)
            NavigationLink { LanguageListView(choosingInput: false) } label: {
                LanguageTile(label: "They read", language: settings.output)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct LanguageTile: View {
    let label: String
    let language: Language

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.5))
            HStack(spacing: 8) {
                Text(language.flag).font(.system(size: 26))
                VStack(alignment: .leading, spacing: 0) {
                    Text(language.native).font(.system(size: 16, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(language.name).font(.system(size: 11, weight: .medium, design: .rounded)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.07)))
    }
}

struct LanguageListView: View {
    @EnvironmentObject var settings: LisanSettings
    @Environment(\.dismiss) private var dismiss
    let choosingInput: Bool
    @State private var query = ""

    private var languages: [Language] {
        let base = choosingInput ? Languages.typeable : Languages.all
        guard !query.isEmpty else { return base }
        return base.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.native.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        List {
            if choosingInput {
                Section {
                    Text("These languages have their own keys on Lisan. You can translate into all \(Languages.all.count) languages.")
                        .font(.system(size: 13, design: .rounded)).foregroundStyle(.secondary)
                }
            }
            ForEach(languages) { lang in
                let selected = (choosingInput ? settings.inputCode : settings.outputCode) == lang.code
                Button {
                    if choosingInput {
                        if lang.code == settings.outputCode { settings.outputCode = settings.inputCode }
                        settings.inputCode = lang.code
                    } else {
                        if lang.code == settings.inputCode, settings.output.canType { settings.inputCode = settings.outputCode }
                        settings.outputCode = lang.code
                    }
                    settings.rememberPair()
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        Text(lang.flag).font(.system(size: 26))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(lang.native).font(.system(size: 17, weight: .semibold, design: .rounded))
                            Text(lang.name).font(.system(size: 13, design: .rounded)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if lang.appleCode != nil {
                            Image(systemName: "arrow.down.circle")
                                .font(.system(size: 12)).foregroundStyle(.secondary)
                                .accessibilityLabel("Also works offline")
                        }
                        if selected { Image(systemName: "checkmark").foregroundStyle(Brand.violet).font(.system(size: 15, weight: .bold)) }
                    }
                }
                .foregroundStyle(.primary)
            }
        }
        .searchable(text: $query, prompt: "Search languages")
        .navigationTitle(choosingInput ? "I type in" : "Translate into")
        .navigationBarTitleDisplayMode(.inline)
        .scrollContentBackground(.hidden)
        .background(Brand.ink)
    }
}

// MARK: - Tone

struct ToneStrip: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Tone.allCases) { tone in
                        let on = settings.tone == tone
                        Button { withAnimation(.easeOut(duration: 0.2)) { settings.tone = tone } } label: {
                            Label(tone.title, systemImage: tone.symbol)
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14).frame(height: 38)
                                .background(Capsule().fill(on ? AnyShapeStyle(Brand.gradient) : AnyShapeStyle(Color.white.opacity(0.08))))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text(settings.tone.subtitle)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.55))
        }
    }
}

// MARK: - Try it

private struct TryItCard: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "text.bubble.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Brand.warm))
            VStack(alignment: .leading, spacing: 2) {
                Text("Try it here").font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text("Type a message and watch it translate").font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.6))
            }
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.white.opacity(0.4))
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Brand.warm, lineWidth: 1).opacity(0.6))
        )
    }
}

// MARK: - Typing

private struct TypingCard: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        GlassCard {
            SectionTitle(text: "Typing", symbol: "keyboard")
            Picker("How the translation goes in", selection: $settings.insertMode) {
                ForEach(InsertMode.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Text(settings.insertMode.subtitle)
                .font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.55))
            Toggle("Show what I typed above the translation", isOn: $settings.showOriginal)
            Toggle("Haptic feedback", isOn: $settings.haptics)
            Toggle("Key click sound", isOn: $settings.keySound)
            Toggle("Auto-capitalize", isOn: $settings.autoCapitalize)
            Toggle("Double space for full stop", isOn: $settings.doubleSpacePeriod)
        }
        .font(.system(size: 15, weight: .medium, design: .rounded))
        .tint(Brand.violet)
    }
}

// MARK: - Engine

private struct EngineCard: View {
    @EnvironmentObject var settings: LisanSettings

    var body: some View {
        GlassCard {
            SectionTitle(text: "Translation", symbol: "sparkles")
            ForEach(EngineChoice.allCases) { choice in
                Button { settings.engine = choice } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: settings.engine == choice ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(settings.engine == choice ? Brand.violet : .white.opacity(0.4))
                            .font(.system(size: 20))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(choice.title).font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                            Text(choice.subtitle).font(.system(size: 13, design: .rounded)).foregroundStyle(.white.opacity(0.55))
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            if #available(iOS 18.0, *) {
                Divider().overlay(Color.white.opacity(0.08))
                NavigationLink { OfflineLanguagesView() } label: {
                    RowLink(symbol: "arrow.down.circle", title: "Offline languages", detail: "Download Apple's translation for your pair")
                }
            }
        }
    }
}
