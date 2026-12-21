import SwiftUI

/// The home screen: a small translator, built like the keyboard it goes with.
struct DeckView: View {
    @EnvironmentObject private var settings: LisanSettings
    @EnvironmentObject private var passes: PassStore
    @State private var text = ""
    @State private var result: TranslationResult?
    @State private var problem: TranslationError?
    @State private var isWorking = false
    @State private var sheet: Sheet?
    @State private var keyboardIsOn = SystemSettings.keyboardIsOn
    @State private var copied = false
    @FocusState private var isTyping: Bool
    @Environment(\.scenePhase) private var phase

    enum Sheet: String, Identifiable {
        case input, output, settings, paywall, setup
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            Well { display }
            languageKeys
            toneKeys
            if !isTyping { footer }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 12)
        .background(Paint.body.ignoresSafeArea())
        .foregroundStyle(Paint.ink)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: isTyping)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .input: LanguagePicker(choosingInput: true)
            case .output: LanguagePicker(choosingInput: false)
            case .settings: SettingsView()
            case .paywall: PaywallView()
            case .setup: SetupView()
            }
        }
        .task(id: Job(text: text, source: settings.inputCode, target: settings.outputCode, tone: settings.tone,
                      engine: settings.engine, unlocked: passes.isUnlocked)) { await translate() }
        .onChange(of: phase) { _, new in if new == .active { keyboardIsOn = SystemSettings.keyboardIsOn } }
        #if DEBUG
        .onAppear {
            if let demo = Demo.screen { sheet = Sheet(rawValue: demo) }
            if Demo.screen == "deck" { text = "I'll be ten minutes late, order without me" }
        }
        #endif
    }

    // MARK: Parts

    private var header: some View {
        HStack {
            Text("Lisan")
                .font(.system(.title2, weight: .heavy).width(.expanded))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if isTyping {
                Button("Done") { isTyping = false }.font(.headline)
            } else {
                Button { sheet = .settings } label: {
                    Image(systemName: "gearshape").font(.system(size: 17, weight: .medium)).frame(width: 44, height: 38)
                }
                .buttonStyle(CapStyle(colors: .plain, radius: 10))
                .accessibilityLabel("Settings")
            }
        }
        .frame(height: 48)
    }

    private var display: some View {
        VStack(spacing: 0) {
            TextField("Type in \(settings.input.name)", text: $text, axis: .vertical)
                .font(.title3)
                .focused($isTyping)
                .environment(\.layoutDirection, settings.input.rtl ? .rightToLeft : .leftToRight)
                .padding(16)
                .frame(maxWidth: .infinity, minHeight: 96, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
                .onTapGesture { isTyping = true }
            Rectangle().fill(Paint.line).frame(height: 1)
            translation
                .frame(maxWidth: .infinity, minHeight: 120, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @ViewBuilder private var translation: some View {
        if !passes.isUnlocked {
            VStack(alignment: .leading, spacing: 12) {
                Text("Translation is locked").font(.title3.weight(.semibold))
                Text("Typing on the keyboard is free. Translating needs a plan, because every translation costs us money.")
                    .font(.subheadline)
                    .foregroundStyle(Paint.faint)
                Button { isTyping = false; sheet = .paywall } label: {
                    Text("See the plans").font(.headline).padding(.horizontal, 18).frame(height: 42)
                }
                .buttonStyle(CapStyle(colors: .signal, depth: 4, radius: 11))
            }
            .padding(16)
        } else if let problem {
            Text(problem.localizedDescription).font(.body).foregroundStyle(Paint.faint).padding(16)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView {
                    Text(result?.text ?? settings.output.native)
                        .font(.title2.weight(.medium))
                        .foregroundStyle(result == nil ? Paint.faint.opacity(0.6) : Paint.ink)
                        .opacity(isWorking && result != nil ? 0.5 : 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, settings.output.rtl ? .rightToLeft : .leftToRight)
                        .contentTransition(.opacity)
                        .animation(.easeOut(duration: 0.2), value: result)
                        .textSelection(.enabled)
                }
                if let result {
                    HStack(spacing: 8) {
                        Button {
                            UIPasteboard.general.string = result.text
                            copied = true
                        } label: {
                            Text(copied ? "Copied" : "Copy").frame(width: 84, height: 36)
                        }
                        ShareLink(item: result.text) { Text("Share").frame(width: 84, height: 36) }
                        Spacer()
                        if result.engine == .onDevice { Text("On-device").font(.footnote).foregroundStyle(Paint.faint) }
                    }
                    .font(.subheadline.weight(.medium))
                    .buttonStyle(CapStyle(colors: .plain, radius: 10))
                }
            }
            .padding(16)
        }
    }

    private var languageKeys: some View {
        HStack(spacing: 8) {
            languageKey(settings.input, hint: "Typing in", opens: .input)
            Button { settings.swap() } label: {
                Image(systemName: "arrow.left.arrow.right").font(.system(size: 16, weight: .semibold)).frame(width: 46, height: 54)
            }
            .buttonStyle(CapStyle(colors: .plain, depth: 4, radius: 11))
            .disabled(!settings.canSwap)
            .accessibilityLabel("Swap languages")
            languageKey(settings.output, hint: "Translating into", opens: .output)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: settings.inputCode)
    }

    private func languageKey(_ language: Language, hint: String, opens: Sheet) -> some View {
        Button { sheet = opens } label: {
            Text(language.native)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
        }
        .buttonStyle(CapStyle(colors: .plain, depth: 4, radius: 11))
        .accessibilityLabel("\(hint) \(language.name)")
    }

    /// One tone at a time: pressing a key lets the last one up.
    private var toneKeys: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Tone.allCases) { tone in
                        let on = settings.tone == tone
                        Button { settings.tone = tone } label: {
                            Text(tone.title).font(.subheadline.weight(.medium)).padding(.horizontal, 14).frame(height: 42)
                        }
                        .buttonStyle(CapStyle(colors: on ? .signal : .plain, selected: on, depth: 4, radius: 10))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(tone)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
            }
            .padding(.horizontal, -16)
            .onAppear { scroll.scrollTo(settings.tone, anchor: .center) }
        }
        .sensoryFeedback(.selection, trigger: settings.tone)
    }

    @ViewBuilder private var footer: some View {
        if !keyboardIsOn {
            Button { sheet = .setup } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Use Lisan in every app").font(.headline)
                        Text("Turn the keyboard on in Settings").font(.subheadline).opacity(0.7)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).opacity(0.5)
                }
                .padding(.horizontal, 16)
                .frame(height: 66)
            }
            .buttonStyle(CapStyle(colors: .plain, depth: 4, radius: 13))
        } else if let pass = passes.pass, passes.isUnlocked {
            UsageMeter(pass: pass)
        }
    }

    // MARK: Translating

    private struct Job: Hashable {
        let text: String, source: String, target: String, tone: Tone, engine: EngineChoice, unlocked: Bool
    }

    private func translate() async {
        copied = false
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, passes.isUnlocked else {
            (result, problem, isWorking) = (nil, nil, false)
            return
        }
        isWorking = true
        try? await Task.sleep(for: .milliseconds(450))
        if Task.isCancelled { return }
        let request = TranslationRequest(text: trimmed, source: settings.input, target: settings.output, tone: settings.tone)
        do {
            result = try await TranslationService.shared.translate(request, engine: settings.engine, hasNetworkAccess: true)
            problem = nil
        } catch is CancellationError {
            return
        } catch {
            problem = error as? TranslationError ?? .failed
        }
        isWorking = false
    }
}

/// How much of the AI allowance is left, as a row of lamps.
struct UsageMeter: View {
    let pass: Pass
    private let lamps = 24

    var body: some View {
        let used = pass.used()
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(pass.renews ? "Today's AI translations" : "3-Day Pass").font(.subheadline.weight(.medium))
                Spacer()
                Text(used >= 1 ? "Used up" : "\(Int((used * 100).rounded()))% used").font(.subheadline).foregroundStyle(Paint.faint)
            }
            HStack(spacing: 3) {
                ForEach(0..<lamps, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Double(i) < used * Double(lamps) ? Paint.signal : Paint.line)
                        .frame(height: 10)
                }
            }
            Text(note).font(.footnote).foregroundStyle(Paint.faint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var note: String {
        if pass.renews { return "Starts again at midnight, Riyadh time" }
        return "Ends \(pass.endsAt.formatted(.dateTime.weekday(.wide).hour().minute()))"
    }
}

struct LanguagePicker: View {
    let choosingInput: Bool
    @EnvironmentObject private var settings: LisanSettings
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var languages: [Language] {
        let all = choosingInput ? Languages.typeable : Languages.all
        return query.isEmpty ? all : all.filter { $0.name.localizedStandardContains(query) || $0.native.localizedStandardContains(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(languages) { language in
                        Button {
                            settings.choose(language, asInput: choosingInput)
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(language.native)
                                    if language.native != language.name { Text(language.name).font(.subheadline).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                if language == (choosingInput ? settings.input : settings.output) {
                                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Paint.signal)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } footer: {
                    if choosingInput { Text("These are the languages with their own keys. You can translate into \(Languages.all.count).") }
                }
            }
            .searchable(text: $query)
            .navigationTitle(choosingInput ? "I'm typing in" : "Translate into")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
