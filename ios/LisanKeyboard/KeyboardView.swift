import SwiftUI
import UIKit

struct KeyboardRootView: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings

    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        ZStack {
            theme.backgroundGradient.ignoresSafeArea()
            VStack(spacing: 0) {
                ToolbarRow(model: model, settings: settings)
                    .frame(height: KeyboardMetrics.toolbarHeight)
                ComposerCard(model: model, settings: settings)
                    .frame(height: KeyboardMetrics.composerHeight)
                ZStack {
                    switch model.panel {
                    case .keys:
                        KeysArea(model: model, settings: settings)
                    case .inputLanguages:
                        LanguagePanel(model: model, settings: settings, choosingInput: true)
                    case .outputLanguages:
                        LanguagePanel(model: model, settings: settings, choosingInput: false)
                    case .tones:
                        TonePanel(model: model, settings: settings)
                    case .reader:
                        ReaderPanel(model: model, settings: settings)
                    }
                }
                .frame(height: KeyboardMetrics.keysHeight)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.panel)
        .preferredColorScheme(theme.isDark ? .dark : .light)
    }
}

// MARK: - Toolbar

private struct ToolbarRow: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        HStack(spacing: 6) {
            Button { model.click(); model.setTranslating(!settings.translateOn) } label: {
                ZStack {
                    Circle().fill(settings.translateOn ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.specialKey))
                    Image(systemName: "character.bubble.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(settings.translateOn ? Color.white : theme.keyText.opacity(0.7))
                }
                .frame(width: 32, height: 32)
            }
            .accessibilityLabel(settings.translateOn ? "Translation on" : "Translation off")

            if settings.translateOn {
                LangPill(text: settings.input.badge, flag: settings.input.flag, theme: theme,
                         active: model.panel == .inputLanguages) {
                    model.click()
                    model.panel = model.panel == .inputLanguages ? .keys : .inputLanguages
                }
                Button { model.swapLanguages() } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(theme.keyText.opacity(settings.canSwap ? 0.85 : 0.3))
                        .frame(width: 26, height: 30)
                }
                .accessibilityLabel("Swap languages")
                LangPill(text: settings.output.badge, flag: settings.output.flag, theme: theme,
                         active: model.panel == .outputLanguages) {
                    model.click()
                    model.panel = model.panel == .outputLanguages ? .keys : .outputLanguages
                }
            } else {
                Text("Translation off")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.barText.opacity(0.6))
            }

            Spacer(minLength: 4)

            if settings.translateOn {
                Button {
                    model.click()
                    model.panel = model.panel == .tones ? .keys : .tones
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: settings.tone.symbol).font(.system(size: 11, weight: .semibold))
                        Text(settings.tone.title).font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(model.panel == .tones ? Color.white : theme.keyText)
                    .padding(.horizontal, 10).frame(height: 30)
                    .background(Capsule().fill(model.panel == .tones ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.specialKey)))
                }
                .accessibilityLabel("Tone: \(settings.tone.title)")
            }

            Button { model.click(); model.readClipboard() } label: {
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(theme.keyText)
                    .frame(width: 32, height: 30)
                    .background(Capsule().fill(theme.specialKey))
            }
            .accessibilityLabel("Translate copied message")
        }
        .padding(.horizontal, 8)
    }
}

private struct LangPill: View {
    let text: String
    let flag: String
    let theme: KeyboardTheme
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(flag).font(.system(size: 13))
                Text(text).font(.system(size: 12, weight: .bold, design: .rounded))
            }
            .foregroundStyle(active ? Color.white : theme.keyText)
            .padding(.horizontal, 9).frame(height: 30)
            .background(Capsule().fill(active ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.specialKey)))
        }
    }
}

// MARK: - Composer (what you typed and its translation)

private struct ComposerCard: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        HStack(spacing: 8) {
            if !settings.translateOn {
                Label("Typing straight into the message", systemImage: "keyboard")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(theme.barText.opacity(0.55))
                Spacer()
            } else if model.source.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Type in \(settings.input.name)")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.barText.opacity(0.85))
                    Text(model.notice ?? hintLine)
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(model.notice == nil ? theme.barText.opacity(0.5) : Color.orange)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "sparkles")
                    .foregroundStyle(theme.accentGradient)
                    .font(.system(size: 16, weight: .semibold))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    if settings.showOriginal {
                        Text(model.source)
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(theme.barText.opacity(0.5))
                            .lineLimit(1).truncationMode(.head)
                            .environment(\.layoutDirection, settings.input.rtl ? .rightToLeft : .leftToRight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Group {
                        if let notice = model.notice, model.translation.isEmpty {
                            Text(notice).foregroundStyle(Color.orange)
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                        } else if model.translation.isEmpty {
                            Text("Translating…").foregroundStyle(theme.barText.opacity(0.45))
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                        } else {
                            Text(model.translation)
                                .foregroundStyle(theme.barText)
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                                .opacity(model.isTranslating ? 0.65 : 1)
                        }
                    }
                    .lineLimit(1).truncationMode(.head)
                    .environment(\.layoutDirection, settings.output.rtl ? .rightToLeft : .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .onTapGesture { model.click(); model.insertTranslation() }

                if model.isTranslating {
                    ProgressView().controlSize(.small).tint(theme.accent)
                }
                Button { model.click(); model.insertOriginal() } label: {
                    Text(settings.input.badge)
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .foregroundStyle(theme.keyText.opacity(0.8))
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(theme.specialKey))
                }
                .accessibilityLabel("Use my original words instead")
                Button { model.click(); model.insertTranslation() } label: {
                    Image(systemName: settings.insertMode == .live ? "checkmark" : "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(theme.accentGradient))
                }
                .accessibilityLabel(settings.insertMode == .live ? "Done, start a new message" : "Insert translation")
            }
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(theme.key.opacity(theme.isDark ? 0.55 : 0.8))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.accent.opacity(model.isTranslating ? 0.55 : 0.15), lineWidth: 1))
        )
        .padding(.horizontal, 6).padding(.vertical, 4)
        .animation(.easeOut(duration: 0.15), value: model.isTranslating)
    }

    private var hintLine: String {
        let engineNote: String
        if !model.hasFullAccess, settings.engine != .onDevice {
            engineNote = " · offline mode"
        } else {
            engineNote = ""
        }
        return "→ \(settings.output.native) · \(settings.tone.title)\(engineNote)"
    }
}

// MARK: - Keys

private struct KeysArea: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        GeometryReader { geo in
            let layout = model.layout
            let rows = KeyLayouts.rows(layout: layout, layer: model.layer)
            let units = max(KeyLayouts.unitsPerRow(layout: layout, layer: model.layer), 10)
            let unit = (geo.size.width - 6) / units
            let rowH = (geo.size.height - 6) / 4
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(spacing: 0) {
                        ForEach(row) { key in
                            KeyButton(key: key, model: model, theme: theme, width: unit * key.width, height: rowH)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .environment(\.layoutDirection, layout == .arabic && model.layer == .letters ? .rightToLeft : .leftToRight)
                }
                BottomRow(model: model, settings: settings, unit: unit, height: rowH)
            }
            .padding(.horizontal, 3)
            .padding(.bottom, 6)
            .overlay(alignment: .top) {
                if let alt = model.alternates {
                    AlternatesBar(options: alt.options, theme: theme) { model.typeAlternate($0) } dismiss: { model.alternates = nil }
                        .padding(.top, 2)
                }
            }
        }
    }
}

private struct BottomRow: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    let unit: CGFloat
    let height: CGFloat
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        HStack(spacing: 0) {
            KeyButton(key: KeyDef(.layer(model.layer == .letters ? .numbers : .letters), width: 1.3),
                      model: model, theme: theme, width: unit * 1.3, height: height)
            if model.needsGlobe {
                GlobeKey(controller: model.controller, tint: UIColor(theme.keyText), background: UIColor(theme.specialKey))
                    .frame(width: unit * 1.15 - 6, height: height - 10)
                    .frame(width: unit * 1.15, height: height)
            }
            SpaceKey(model: model, settings: settings, height: height)
            KeyButton(key: KeyDef(.char(model.layout == .arabic ? "،" : "."), width: 1, alternates: [".", ",", "!", "?", "،", "؟"],
                                  id: "punct"),
                      model: model, theme: theme, width: unit, height: height)
            ReturnKey(model: model, theme: theme, width: unit * 2, height: height)
        }
    }
}

struct KeyButton: View {
    let key: KeyDef
    @ObservedObject var model: KeyboardModel
    let theme: KeyboardTheme
    let width: CGFloat
    let height: CGFloat

    @State private var pressed = false
    @State private var longFired = false
    @State private var timer: Timer?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(fill)
                .shadow(color: .black.opacity(theme.isDark ? 0.35 : 0.18), radius: 0, x: 0, y: 1)
            label
        }
        .frame(width: max(width - 6, 1), height: max(height - 10, 1))
        .overlay(alignment: .top) {
            if pressed, let c = pressedChar, model.alternates == nil {
                Text(display(c))
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(theme.keyText)
                    .frame(width: max(width + 8, 46), height: 52)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(theme.key)
                        .shadow(color: .black.opacity(0.3), radius: 4, y: 2))
                    .offset(y: -56)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !pressed { begin() } }
                .onEnded { _ in end() }
        )
        .zIndex(pressed ? 1 : 0)
        .accessibilityElement()
        .accessibilityLabel(accessibilityName)
        .accessibilityAddTraits(.isKeyboardKey)
        .accessibilityAction { model.press(key) }
    }

    private var pressedChar: String? {
        if case .char(let c) = key.action { return c }
        return nil
    }

    private var fill: Color {
        if key.isSpecial {
            if case .shift = key.action, model.shift != .off { return theme.key }
            return pressed ? theme.key : theme.specialKey
        }
        return pressed ? theme.specialKey : theme.key
    }

    @ViewBuilder private var label: some View {
        switch key.action {
        case .char(let c):
            Text(display(c))
                .font(.system(size: model.layout == .arabic && model.layer == .letters ? 21 : 23, weight: .regular))
                .foregroundStyle(theme.keyText)
        case .shift:
            Image(systemName: model.shift == .locked ? "capslock.fill" : (model.shift == .on ? "shift.fill" : "shift"))
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(model.shift == .off ? theme.keyText : theme.accent)
        case .delete:
            Image(systemName: "delete.left").font(.system(size: 17, weight: .medium)).foregroundStyle(theme.keyText)
        case .layer(let l):
            Text(l == .letters ? lettersLabel : (l == .numbers ? "123" : "#+="))
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(theme.keyText)
        case .space, .returnKey, .globe:
            EmptyView()
        }
    }

    private var lettersLabel: String {
        switch model.layout {
        case .arabic: return "أب"
        case .cyrillic: return "АБВ"
        case .latin: return "ABC"
        }
    }

    private func display(_ c: String) -> String {
        guard model.layer == .letters, KeyLayouts.hasCase(model.layout) else { return c }
        return model.shift == .off ? c : c.uppercased()
    }

    private var accessibilityName: String {
        switch key.action {
        case .char(let c): return display(c)
        case .shift: return "Shift"
        case .delete: return "Delete"
        case .layer(let l): return l == .letters ? "Letters" : (l == .numbers ? "Numbers" : "Symbols")
        default: return ""
        }
    }

    private func begin() {
        pressed = true
        longFired = false
        timer?.invalidate()
        switch key.action {
        case .delete:
            model.press(key)
            longFired = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { _ in
                timer = Timer.scheduledTimer(withTimeInterval: 0.085, repeats: true) { _ in
                    Task { @MainActor in model.press(key) }
                }
            }
        case .char:
            guard !key.alternates.isEmpty else { return }
            timer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: false) { _ in
                Task { @MainActor in
                    longFired = true
                    pressed = false
                    let base: String
                    if case .char(let c) = key.action { base = display(c) } else { base = "" }
                    var seen = Set<String>()
                    let options = ([base] + key.alternates.map(display)).filter { seen.insert($0).inserted }
                    model.alternates = (key: base, options: options)
                }
            }
        default:
            break
        }
    }

    private func end() {
        timer?.invalidate()
        timer = nil
        let wasPressed = pressed
        pressed = false
        if !longFired && wasPressed {
            model.press(key)
        }
        longFired = false
    }
}

private struct SpaceKey: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    let height: CGFloat
    @State private var pressed = false
    @State private var lastX: CGFloat = 0
    @State private var moved = false

    var body: some View {
        let theme = settings.theme
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(pressed ? theme.specialKey : theme.key)
                .shadow(color: .black.opacity(theme.isDark ? 0.35 : 0.18), radius: 0, x: 0, y: 1)
            Text(label)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(theme.keyText.opacity(0.55))
                .lineLimit(1)
                .padding(.horizontal, 6)
        }
        .padding(.horizontal, 3).padding(.vertical, 5)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { v in
                    if !pressed { pressed = true; lastX = v.location.x; moved = false }
                    let dx = v.location.x - lastX
                    if abs(dx) > 11 {
                        moved = true
                        model.moveCursor(by: dx > 0 ? 1 : -1)
                        lastX = v.location.x
                    }
                }
                .onEnded { _ in
                    pressed = false
                    if !moved { model.press(KeyDef(.space)) }
                    moved = false
                }
        )
        .accessibilityElement()
        .accessibilityLabel("Space")
        .accessibilityAddTraits(.isKeyboardKey)
        .accessibilityAction { model.press(KeyDef(.space)) }
    }

    private var label: String {
        settings.translateOn ? "\(settings.input.native)  →  \(settings.output.native)" : settings.input.native
    }
}

private struct ReturnKey: View {
    @ObservedObject var model: KeyboardModel
    let theme: KeyboardTheme
    let width: CGFloat
    let height: CGFloat
    @State private var pressed = false

    var body: some View {
        let title = model.controller?.returnKeyTitle ?? "return"
        let emphasized = title != "return"
        ZStack {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(emphasized ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(pressed ? theme.key : theme.specialKey))
                .shadow(color: .black.opacity(theme.isDark ? 0.35 : 0.18), radius: 0, x: 0, y: 1)
                .opacity(pressed && emphasized ? 0.75 : 1)
            if title == "return" {
                Image(systemName: "return").font(.system(size: 17, weight: .medium)).foregroundStyle(theme.keyText)
            } else {
                Text(title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(.white)
            }
        }
        .frame(width: width - 6, height: height - 10)
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in pressed = true }
                .onEnded { _ in pressed = false; model.press(KeyDef(.returnKey)) }
        )
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isKeyboardKey)
        .accessibilityAction { model.press(KeyDef(.returnKey)) }
    }
}

private struct AlternatesBar: View {
    let options: [String]
    let theme: KeyboardTheme
    let pick: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.self) { s in
                Button { pick(s) } label: {
                    Text(s)
                        .font(.system(size: 24))
                        .foregroundStyle(theme.keyText)
                        .frame(width: 40, height: 44)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(theme.key))
                }
            }
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(theme.keyText.opacity(0.7))
                    .frame(width: 32, height: 44)
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.specialKey)
            .shadow(color: .black.opacity(0.35), radius: 8, y: 3))
    }
}

// MARK: - Panels

private struct PanelHeader: View {
    let title: String
    let theme: KeyboardTheme
    let close: () -> Void

    var body: some View {
        HStack {
            Text(title).font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(theme.barText)
            Spacer()
            Button(action: close) {
                Image(systemName: "keyboard.chevron.compact.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.keyText)
                    .frame(width: 40, height: 30)
                    .background(Capsule().fill(theme.specialKey))
            }
        }
        .padding(.horizontal, 12).padding(.top, 6)
    }
}

private struct LanguagePanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    let choosingInput: Bool
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        VStack(spacing: 6) {
            PanelHeader(title: choosingInput ? "I'm typing in" : "Translate into", theme: theme) { model.panel = .keys }
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    let recents = settings.recentLanguagePairs.filter { $0.0.canType }
                    if !recents.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                ForEach(Array(recents.enumerated()), id: \.offset) { _, pair in
                                    Button {
                                        model.click()
                                        model.selectInput(pair.0)
                                        model.selectOutput(pair.1)
                                    } label: {
                                        Text("\(pair.0.flag) \(pair.0.badge) → \(pair.1.flag) \(pair.1.badge)")
                                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                                            .foregroundStyle(theme.keyText)
                                            .padding(.horizontal, 10).frame(height: 28)
                                            .background(Capsule().fill(theme.specialKey))
                                    }
                                }
                            }
                            .padding(.horizontal, 10)
                        }
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                        ForEach(choosingInput ? Languages.typeable : Languages.all) { lang in
                            let selected = (choosingInput ? settings.inputCode : settings.outputCode) == lang.code
                            Button {
                                model.click()
                                if choosingInput { model.selectInput(lang) } else { model.selectOutput(lang) }
                            } label: {
                                HStack(spacing: 8) {
                                    Text(lang.flag).font(.system(size: 20))
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(lang.native).font(.system(size: 14, weight: .semibold, design: .rounded))
                                            .foregroundStyle(selected ? Color.white : theme.keyText).lineLimit(1)
                                        Text(lang.name).font(.system(size: 10, weight: .medium, design: .rounded))
                                            .foregroundStyle(selected ? Color.white.opacity(0.8) : theme.keyText.opacity(0.5)).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    if selected { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white) }
                                }
                                .padding(.horizontal, 10).frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(selected ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.key)))
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    if choosingInput {
                        Text("Languages with their own keys are shown here. You can translate into every language on the right-hand list.")
                            .font(.system(size: 10, weight: .medium, design: .rounded))
                            .foregroundStyle(theme.barText.opacity(0.45))
                            .padding(.horizontal, 14)
                    }
                }
                .padding(.bottom, 10)
            }
        }
    }
}

private struct TonePanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        VStack(spacing: 6) {
            PanelHeader(title: "How should it sound?", theme: theme) { model.panel = .keys }
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                    ForEach(Tone.allCases) { tone in
                        let selected = settings.tone == tone
                        Button { model.click(); model.selectTone(tone) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: tone.symbol)
                                    .font(.system(size: 15, weight: .semibold))
                                    .frame(width: 22)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(tone.title).font(.system(size: 14, weight: .semibold, design: .rounded))
                                    Text(tone.subtitle).font(.system(size: 10, weight: .medium, design: .rounded))
                                        .opacity(0.65).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .foregroundStyle(selected ? Color.white : theme.keyText)
                            .padding(.horizontal, 10).frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(selected ? AnyShapeStyle(theme.accentGradient) : AnyShapeStyle(theme.key)))
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
                if settings.engine == .onDevice {
                    Text("Tones need AI translation. Offline translation keeps a neutral tone.")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.barText.opacity(0.45))
                }
            }
        }
    }
}

private struct ReaderPanel: View {
    @ObservedObject var model: KeyboardModel
    @ObservedObject var settings: LisanSettings
    @State private var copied = false
    private var theme: KeyboardTheme { settings.theme }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PanelHeader(title: "Their message, in \(settings.input.name)", theme: theme) { model.panel = .keys }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.readerText)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(theme.barText.opacity(0.55))
                        .lineLimit(3)
                    if model.readerBusy {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small).tint(theme.accent)
                            Text("Translating…").font(.system(size: 15, weight: .semibold, design: .rounded))
                                .foregroundStyle(theme.barText.opacity(0.6))
                        }
                    } else {
                        Text(model.readerResult)
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .foregroundStyle(theme.barText)
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, settings.input.rtl ? .rightToLeft : .leftToRight)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.key.opacity(0.7)))
                .padding(.horizontal, 10)
            }
            HStack(spacing: 8) {
                Button {
                    model.click()
                    if model.hasFullAccess { UIPasteboard.general.string = model.readerResult; copied = true }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(theme.keyText)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(Capsule().fill(theme.specialKey))
                }
                Button { model.click(); model.panel = .keys } label: {
                    Label("Reply", systemImage: "arrowshape.turn.up.left.fill")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 38)
                        .background(Capsule().fill(theme.accentGradient))
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 8)
        }
        .onChange(of: model.readerText) { _, _ in copied = false }
    }
}
