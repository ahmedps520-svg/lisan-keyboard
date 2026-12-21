import StoreKit
import SwiftUI
#if canImport(Translation)
import Translation
#endif

struct SettingsView: View {
    @EnvironmentObject private var settings: LisanSettings
    @EnvironmentObject private var passes: PassStore
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var isManaging = false
    @State private var showsPlans = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Keys") {
                    MaterialPicker()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                Section {
                    Picker("Translation goes in", selection: $settings.insertMode) {
                        ForEach(InsertMode.allCases) { Text($0.title).tag($0) }
                    }
                    if settings.insertMode == .preview {
                        Toggle("Show what I typed", isOn: $settings.showOriginal)
                    }
                } footer: {
                    Text(settings.insertMode.subtitle)
                }
                Section("Typing") {
                    Toggle("Capitalize sentences", isOn: $settings.autoCapitalize)
                    Toggle("Double space for a full stop", isOn: $settings.doubleSpacePeriod)
                    Toggle("Vibrate on each key", isOn: $settings.haptics)
                    Toggle("Key sounds", isOn: $settings.keySound)
                }
                Section {
                    Picker("Translator", selection: $settings.engine) {
                        ForEach(EngineChoice.allCases) { Text($0.title).tag($0) }
                    }
                    if #available(iOS 26.0, *) {
                        NavigationLink("Download for offline use") { OfflineLanguagesView() }
                    }
                } footer: {
                    Text(settings.engine.subtitle)
                }
                Section("Plan") {
                    if let pass = passes.pass, let plan = pass.plan, passes.isUnlocked {
                        LabeledContent(plan.title, value: "\(pass.renews ? "Renews" : "Ends") \(pass.endsAt.formatted(date: .abbreviated, time: pass.renews ? .omitted : .shortened))")
                        if pass.renews { Button("Manage subscription") { isManaging = true } } else { Button("See the plans") { showsPlans = true } }
                    } else {
                        Button("Unlock translation") { showsPlans = true }
                        Button("Restore purchases") { Task { await store.restore() } }.disabled(store.isBuying)
                    }
                }
                Section("Help") {
                    NavigationLink("Set up the keyboard") { SetupView().navigationBarBackButtonHidden() }
                    NavigationLink("Tips") { TipsView() }
                    Link("Contact", destination: LisanConfig.support)
                    Link("Terms", destination: LisanConfig.terms)
                    Link("Privacy", destination: LisanConfig.privacy)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .manageSubscriptionsSheet(isPresented: $isManaging)
        .sheet(isPresented: $showsPlans) { PaywallView() }
    }
}

/// Each choice is three real keys made of that material.
private struct MaterialPicker: View {
    @EnvironmentObject private var settings: LisanSettings

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(Materials.all) { material in
                    let on = settings.material == material
                    Button { settings.materialID = material.id } label: {
                        VStack(spacing: 10) {
                            HStack(spacing: 5) {
                                cap("ض", material.key)
                                cap("A", material.modifier)
                                cap("↵", material.accent)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color(UIColor(light: 0xD1D3D9, dark: 0x222224))))
                            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Paint.signal : .clear, lineWidth: 2.5))
                            Text(material.name).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? Color.primary : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(material.name)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
            .padding(.vertical, 4)
        }
        .sensoryFeedback(.selection, trigger: settings.materialID)
    }

    private func cap(_ legend: String, _ colors: CapColors) -> some View {
        Cap(colors: colors, radius: 8) { Text(legend).font(.system(size: 21)).frame(width: 34, height: 42) }
    }
}

private struct TipsView: View {
    private let tips: [(String, String)] = [
        ("Read what they sent", "Copy their message, then tap the clipboard key above the keyboard. You'll see it in your language."),
        ("Send your own words", "Tap the key with your language's letters to put back exactly what you typed."),
        ("Turn translation off for a moment", "Tap the Aع key. The keyboard types normally until you tap it again."),
        ("Move the cursor", "Slide along the space bar."),
        ("More letters", "Hold a key, slide to the letter you want and lift. Hold ل for لا, or the dotted circle for tashkeel."),
        ("Quick numbers", "Slide from ١٢٣ to a number without lifting. The letters come straight back."),
        ("Delete faster", "Keep holding delete and it starts taking whole words."),
    ]

    var body: some View {
        List(tips, id: \.0) { tip in
            VStack(alignment: .leading, spacing: 4) {
                Text(tip.0).font(.headline)
                Text(tip.1).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .navigationTitle("Tips")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Downloads Apple's translation for the current pair, used offline and when the AI allowance is used up.
@available(iOS 26.0, *)
private struct OfflineLanguagesView: View {
    @EnvironmentObject private var settings: LisanSettings
    @State private var status: LanguageAvailability.Status?
    @State private var download: TranslationSession.Configuration?

    var body: some View {
        Form {
            Section {
                LabeledContent("\(settings.input.name) → \(settings.output.name)", value: label)
                if status == .supported, let from = settings.input.appleCode, let to = settings.output.appleCode {
                    Button("Download") {
                        download = .init(source: Locale.Language(identifier: from), target: Locale.Language(identifier: to))
                    }
                }
            } footer: {
                Text("Apple's own translation runs on your iPhone, without internet and without tones. Lisan uses it when you're offline or when the day's AI allowance is used up.")
            }
        }
        .navigationTitle("Offline")
        .navigationBarTitleDisplayMode(.inline)
        .task { await check() }
        .translationTask(download) { session in
            try? await session.prepareTranslation()
            await check()
        }
    }

    private var label: String {
        switch status {
        case .installed: return "Downloaded"
        case .supported: return "Not downloaded"
        case .unsupported: return "Not offered by Apple"
        default: return "Checking"
        }
    }

    private func check() async {
        guard let from = settings.input.appleCode, let to = settings.output.appleCode, from != to else {
            status = .unsupported
            return
        }
        status = await LanguageAvailability().status(from: Locale.Language(identifier: from), to: Locale.Language(identifier: to))
    }
}
