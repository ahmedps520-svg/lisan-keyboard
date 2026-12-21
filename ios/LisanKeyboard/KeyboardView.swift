import SwiftUI
import UIKit

struct KeyboardRootView: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    @ObservedObject var passes: PassStore
    var configureGlobe: ((UIButton) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let showsKeys = model.panel == .keys
        VStack(spacing: 0) {
            MessageBar(model: model, settings: settings)
                .frame(height: KeyboardMetrics.bar)
            ZStack {
                KeySurface(state: model.keys, onAction: model.press, onTouchDown: model.click,
                           onCursor: model.moveCursor, configureGlobe: configureGlobe)
                    .opacity(showsKeys ? 1 : 0)
                    .offset(y: showsKeys || reduceMotion ? 0 : 24)
                    .allowsHitTesting(showsKeys)
                    .accessibilityHidden(!showsKeys)
                if !showsKeys {
                    panel
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .frame(height: KeyboardMetrics.keys)
            // The enlarged letter of a top-row key rises over the bar.
            .zIndex(1)
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.panel)
        // The bar and keys keep their places when the iPhone itself is set to Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .dynamicTypeSize(.large)
    }

    @ViewBuilder private var panel: some View {
        switch model.panel {
        case .keys: EmptyView()
        case .inputLanguages: LanguagePanel(model: model, settings: settings, choosingInput: true)
        case .outputLanguages: LanguagePanel(model: model, settings: settings, choosingInput: false)
        case .tones: TonePanel(model: model, settings: settings)
        case .emoji: EmojiPanel(model: model, material: settings.material)
        case .reader: ReaderPanel(model: model, settings: settings)
        }
    }
}

// MARK: - The bar above the keys

/// Shows the languages while nothing is typed, and the message and its translation while something is.
private struct MessageBar: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings

    private var isComposing: Bool { model.translating && !model.source.isEmpty }

    var body: some View {
        ZStack {
            if let notice = model.notice {
                Text(notice)
                    .font(.system(size: 14, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .top).combined(with: .opacity))
            } else if isComposing {
                ComposingBar(model: model, settings: settings)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                IdleBar(model: model, settings: settings)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.18), value: isComposing)
        .animation(.easeOut(duration: 0.18), value: model.notice)
    }
}

private struct IdleBar: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var material: KeyMaterial { settings.material }

    var body: some View {
        HStack(spacing: 6) {
            Button { model.click(); model.toggleTranslating() } label: {
                Text("Aع")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 38, height: 33)
            }
            .buttonStyle(CapStyle(colors: model.translating ? material.accent : material.modifier, selected: model.translating, depth: 2.5))
            .disabled(!model.canTranslate)
            .accessibilityLabel("Translation")
            .accessibilityValue(model.translating ? "On" : "Off")

            if model.translating {
                panelKey(settings.input.native, .inputLanguages, label: "Typing in \(settings.input.name)")
                Button { model.click(); model.swapLanguages() } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 22, height: 33)
                }
                .buttonStyle(.plain)
                .opacity(settings.canSwap ? 0.8 : 0.25)
                .accessibilityLabel("Swap languages")
                panelKey(settings.output.native, .outputLanguages, label: "Translating into \(settings.output.name)")
                Spacer(minLength: 0)
                panelKey(settings.tone.title, .tones, label: "Tone: \(settings.tone.title)")
                Button { model.click(); model.readClipboard() } label: {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 14, weight: .medium))
                        .frame(width: 36, height: 33)
                }
                .buttonStyle(CapStyle(colors: material.modifier, depth: 2.5))
                .accessibilityLabel("Translate a copied message")
            } else {
                Text(whyNot)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.leading, 4)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 7)
    }

    private var whyNot: String {
        if !model.hasFullAccess { return "To translate, allow Full Access in Settings › Apps › Lisan › Keyboards." }
        if !model.canTranslate { return "Typing works as usual. Open the Lisan app to unlock translation." }
        if model.fieldTakesPlainText { return "This field takes exactly what you type." }
        return "Translation is off"
    }

    private func panelKey(_ title: String, _ panel: KeyboardPanel, label: String) -> some View {
        Button { model.click(); model.panel = model.panel == panel ? .keys : panel } label: {
            Text(title)
                .font(.system(size: 14, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 9)
                .frame(height: 33)
        }
        .buttonStyle(CapStyle(colors: model.panel == panel ? material.accent : material.key, selected: model.panel == panel, depth: 2.5))
        .accessibilityLabel(label)
    }
}

private struct ComposingBar: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var live: Bool { settings.insertMode == .live }
    private var material: KeyMaterial { settings.material }

    var body: some View {
        HStack(spacing: 7) {
            VStack(spacing: 1) {
                // In live mode the translation is already in the message, so what you typed always shows here.
                if settings.showOriginal || live {
                    line(Text(model.source), rtl: settings.input.rtl, caret: true)
                        .font(.system(size: live ? 16 : 13))
                        .foregroundStyle(live ? .primary : .secondary)
                }
                line(Text(model.translation.isEmpty ? "…" : model.translation), rtl: settings.output.rtl, caret: false)
                    .font(.system(size: live ? 13 : 17, weight: live ? .regular : .medium))
                    .foregroundStyle(live ? .secondary : .primary)
                    .opacity(model.isWorking ? 0.55 : 1)
                    .contentTransition(.opacity)
                    .animation(.easeOut(duration: 0.15), value: model.translation)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.click(); model.commit() }

            Button { model.click(); model.insertOriginal() } label: {
                Text(settings.input.badge)
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 36, height: 33)
            }
            .buttonStyle(CapStyle(colors: material.modifier, depth: 2.5))
            .accessibilityLabel("Use my original words")

            Button { model.click(); model.commit() } label: {
                ZStack {
                    if model.isWorking {
                        ProgressView().controlSize(.small).tint(Color(material.accent.legend))
                    } else {
                        Image(systemName: live ? "checkmark" : "arrow.up").font(.system(size: 15, weight: .bold))
                    }
                }
                .frame(width: 42, height: 33)
            }
            .buttonStyle(CapStyle(colors: material.accent, depth: 2.5))
            .accessibilityLabel(live ? "Finish this message" : "Insert the translation")
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
    }

    private func line(_ text: Text, rtl: Bool, caret: Bool) -> some View {
        HStack(spacing: 1.5) {
            text.lineLimit(1).truncationMode(.head)
            if caret { Caret(color: Color(material.accent.top)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
    }
}

private struct Caret: View {
    let color: Color

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.53)) { t in
            RoundedRectangle(cornerRadius: 1).fill(color)
                .frame(width: 2, height: 17)
                .opacity(Int(t.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0 ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Panels

private struct PanelTitle: View {
    let text: String
    @ObservedObject var model: KeyboardModel
    let material: KeyMaterial

    var body: some View {
        HStack {
            Text(text).font(.system(size: 15, weight: .semibold))
            Spacer()
            Button { model.click(); model.panel = .keys } label: {
                Image(systemName: "keyboard")
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 46, height: 30)
            }
            .buttonStyle(CapStyle(colors: material.modifier, depth: 2.5))
            .accessibilityLabel("Back to the keys")
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .padding(.top, 2)
    }
}

private struct LanguagePanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    let choosingInput: Bool

    var body: some View {
        let material = settings.material
        let current = choosingInput ? settings.input : settings.output
        VStack(spacing: 6) {
            PanelTitle(text: choosingInput ? "I'm typing in" : "Translate into", model: model, material: material)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    if settings.recentLanguagePairs.count > 1 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(settings.recentLanguagePairs.enumerated()), id: \.offset) { _, pair in
                                    Button { model.click(); model.select(pair: pair) } label: {
                                        Text("\(pair.0.badge) → \(pair.1.badge)")
                                            .font(.system(size: 13, weight: .medium))
                                            .padding(.horizontal, 10)
                                            .frame(height: 28)
                                    }
                                    .buttonStyle(CapStyle(colors: material.modifier, depth: 2, radius: 7))
                                    .accessibilityLabel("\(pair.0.name) to \(pair.1.name)")
                                }
                            }
                            .padding(.horizontal, 7)
                        }
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                        ForEach(choosingInput ? Languages.typeable : Languages.all) { language in
                            Choice(title: language.native, detail: language.name, selected: language == current, material: material) {
                                model.click()
                                model.select(language, asInput: choosingInput)
                            }
                        }
                    }
                    .padding(.horizontal, 7)
                }
                .padding(.bottom, 10)
            }
        }
    }
}

private struct TonePanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings

    var body: some View {
        VStack(spacing: 6) {
            PanelTitle(text: "How it should sound", model: model, material: settings.material)
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible())], spacing: 6) {
                    ForEach(Tone.allCases) { tone in
                        Choice(title: tone.title, detail: tone.subtitle, selected: settings.tone == tone, material: settings.material) {
                            model.click()
                            model.select(tone)
                        }
                    }
                }
                .padding(.horizontal, 7)
                if settings.engine == .onDevice {
                    Text("Tones need the AI translator. On-device translation keeps a neutral tone.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                }
            }
        }
    }
}

private struct Choice: View {
    let title: String
    let detail: String
    let selected: Bool
    let material: KeyMaterial
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 15, weight: .medium))
                Text(detail).font(.system(size: 11)).opacity(0.65)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 43)
        }
        .buttonStyle(CapStyle(colors: selected ? material.accent : material.key, selected: selected, depth: 2.5))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct ReaderPanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings

    var body: some View {
        VStack(spacing: 6) {
            PanelTitle(text: "Their message, in \(settings.input.name)", model: model, material: settings.material)
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(model.readerText)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .environment(\.layoutDirection, settings.output.rtl ? .rightToLeft : .leftToRight)
                    if model.readerBusy {
                        ProgressView().frame(maxWidth: .infinity)
                    } else {
                        Text(model.readerResult)
                            .font(.system(size: 18))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .environment(\.layoutDirection, settings.input.rtl ? .rightToLeft : .leftToRight)
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.2), value: model.readerBusy)
                .padding(.horizontal, 12)
            }
            HStack(spacing: 6) {
                wideKey("Copy", colors: settings.material.key, action: model.copyReaderResult)
                    .disabled(model.readerBusy)
                wideKey("Reply", colors: settings.material.accent) { model.panel = .keys }
            }
            .padding(.horizontal, 7)
            .padding(.bottom, 6)
        }
    }

    private func wideKey(_ title: String, colors: CapColors, action: @escaping () -> Void) -> some View {
        Button { model.click(); action() } label: {
            Text(title).font(.system(size: 15, weight: .medium)).frame(maxWidth: .infinity).frame(height: 36)
        }
        .buttonStyle(CapStyle(colors: colors, depth: 2.5))
    }
}
