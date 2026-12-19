import UIKit
import SwiftUI
import AudioToolbox

enum ShiftState { case off, on, locked }

enum KeyboardPanel: Equatable {
    case keys
    case inputLanguages
    case outputLanguages
    case tones
    case reader   // shows a translation of copied or selected text
}

/// The keyboard's brain: what's been typed, its translation, and how it gets into the text field.
@MainActor
final class KeyboardModel: ObservableObject {
    let settings: LisanSettings
    weak var controller: KeyboardViewController?

    // What the user typed in their own language, and its translation.
    @Published var source = ""
    @Published var translation = ""
    @Published var isTranslating = false
    @Published var notice: String?
    @Published var engineUsed: EngineUsed?

    @Published var layer: KeyLayer = .letters
    @Published var shift: ShiftState = .on
    @Published var panel: KeyboardPanel = .keys
    @Published var alternates: (key: String, options: [String])?
    @Published var readerText = ""
    @Published var readerResult = ""
    @Published var readerBusy = false

    @Published var hasFullAccess = false
    @Published var needsGlobe = true

    /// The translation currently sitting in the text field (live mode), so it can be replaced as it improves.
    private var insertedText = ""
    private var translateTask: Task<Void, Never>?
    private var lastShiftTap: Date?
    private var lastSpaceTap: Date?
    private var feedback = UIImpactFeedbackGenerator(style: .light)

    init(settings: LisanSettings) {
        self.settings = settings
    }

    var proxy: UITextDocumentProxy? { controller?.textDocumentProxy }
    var theme: KeyboardTheme { settings.theme }
    var layout: KeyLayout { settings.input.layout ?? .latin }
    var translating: Bool { settings.translateOn }

    // MARK: Keys

    func press(_ key: KeyDef) {
        click()
        alternates = nil
        switch key.action {
        case .char(let c): typeText(applyShift(c))
        case .shift: toggleShift()
        case .delete: deleteBackward()
        case .space: space()
        case .returnKey: returnKey()
        case .layer(let l): layer = l
        case .globe: break
        }
    }

    func typeAlternate(_ s: String) {
        click()
        alternates = nil
        typeText(applyShift(s))
    }

    private func applyShift(_ c: String) -> String {
        guard layer == .letters, KeyLayouts.hasCase(layout), shift != .off else { return c }
        return c.uppercased()
    }

    private func typeText(_ s: String) {
        if translating {
            source += s
            scheduleTranslation()
        } else {
            proxy?.insertText(s)
        }
        if shift == .on { shift = .off }
        if layer != .letters, s == "'" || s == "\"" { layer = .letters }
    }

    func toggleShift() {
        let now = Date()
        if let last = lastShiftTap, now.timeIntervalSince(last) < 0.3 {
            shift = .locked
        } else {
            shift = (shift == .off) ? .on : .off
        }
        lastShiftTap = now
    }

    func deleteBackward() {
        if translating, !source.isEmpty {
            source.removeLast()
            if source.isEmpty {
                clearInserted()
                translation = ""
                translateTask?.cancel()
                isTranslating = false
            } else {
                scheduleTranslation()
            }
        } else {
            proxy?.deleteBackward()
        }
        updateAutoShift()
    }

    func space() {
        let now = Date()
        if settings.doubleSpacePeriod, let last = lastSpaceTap, now.timeIntervalSince(last) < 0.35, endsWithSingleSpaceAfterWord() {
            // Double space: replace the space with ". "
            if translating {
                source.removeLast()
                source += ". "
                scheduleTranslation(immediate: true)
            } else {
                proxy?.deleteBackward()
                proxy?.insertText(". ")
            }
            lastSpaceTap = nil
            if KeyLayouts.hasCase(layout), settings.autoCapitalize { shift = .on }
            return
        }
        lastSpaceTap = now
        if translating {
            source += " "
            scheduleTranslation(immediate: true)
        } else {
            proxy?.insertText(" ")
        }
        if layer != .letters { layer = .letters }
        updateAutoShift()
    }

    private func endsWithSingleSpaceAfterWord() -> Bool {
        let text = translating ? source : (proxy?.documentContextBeforeInput ?? "")
        guard text.hasSuffix(" "), text.count >= 2 else { return false }
        let prev = text[text.index(text.endIndex, offsetBy: -2)]
        return prev.isLetter || prev.isNumber
    }

    func returnKey() {
        if translating, !source.isEmpty {
            commit(thenInsert: "\n")
        } else {
            proxy?.insertText("\n")
        }
        updateAutoShift()
    }

    /// Moves the cursor (space-bar drag) when typing straight into the field.
    func moveCursor(by offset: Int) {
        guard !translating || source.isEmpty else { return }
        proxy?.adjustTextPosition(byCharacterOffset: offset)
    }

    private func updateAutoShift() {
        guard settings.autoCapitalize, KeyLayouts.hasCase(layout), shift != .locked else { return }
        let text = translating ? source : (proxy?.documentContextBeforeInput ?? "")
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if text.isEmpty || trimmed.isEmpty || trimmed.hasSuffix(".") || trimmed.hasSuffix("!") || trimmed.hasSuffix("?") || text.hasSuffix("\n") {
            shift = .on
        } else if shift == .on, !text.hasSuffix(" ") {
            shift = .off
        }
    }

    // MARK: Translation

    func scheduleTranslation(immediate: Bool = false) {
        translateTask?.cancel()
        let text = source
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            translation = ""
            isTranslating = false
            return
        }
        isTranslating = true
        let req = TranslationRequest(text: text, source: settings.input, target: settings.output, tone: settings.tone)
        let engine = settings.engine
        let access = hasFullAccess
        translateTask = Task { @MainActor [weak self] in
            // Wait for a short pause in typing so we don't translate every letter.
            try? await Task.sleep(nanoseconds: immediate ? 120_000_000 : 380_000_000)
            if Task.isCancelled { return }
            do {
                let (result, used) = try await TranslationService.shared.translate(req, engine: engine, hasNetworkAccess: access)
                if Task.isCancelled { return }
                guard let self, self.source == text else { return }
                self.translation = result
                self.engineUsed = used
                self.notice = nil
                self.isTranslating = false
                if self.settings.insertMode == .live { self.writeLive(result) }
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.source == text else { return }
                self.isTranslating = false
                self.notice = (error as? LocalizedError)?.errorDescription ?? "Couldn't translate"
            }
        }
    }

    /// Replaces the translation already in the field with the newer one.
    private func writeLive(_ text: String) {
        guard let proxy else { return }
        if !insertedText.isEmpty, fieldEndsWithInserted() {
            for _ in 0..<insertedText.count { proxy.deleteBackward() }
        }
        proxy.insertText(text)
        insertedText = text
    }

    private func fieldEndsWithInserted() -> Bool {
        let before = proxy?.documentContextBeforeInput ?? ""
        let n = min(before.count, insertedText.count)
        guard n > 0 else { return false }
        return before.suffix(n) == insertedText.suffix(n)
    }

    private func clearInserted() {
        guard let proxy, !insertedText.isEmpty, fieldEndsWithInserted() else { insertedText = ""; return }
        for _ in 0..<insertedText.count { proxy.deleteBackward() }
        insertedText = ""
    }

    /// Finishes the current message: makes sure its final translation is in the field, then starts fresh.
    func commit(thenInsert extra: String = "") {
        translateTask?.cancel()
        let text = source
        let finish: (String) -> Void = { [weak self] result in
            guard let self else { return }
            if self.settings.insertMode == .live {
                self.writeLive(result)
            } else {
                self.proxy?.insertText(result)
            }
            if !extra.isEmpty { self.proxy?.insertText(extra) }
            self.resetComposition()
        }
        if !translation.isEmpty, !isTranslating {
            finish(translation)
            return
        }
        isTranslating = true
        let req = TranslationRequest(text: text, source: settings.input, target: settings.output, tone: settings.tone)
        let engine = settings.engine, access = hasFullAccess
        translateTask = Task { @MainActor [weak self] in
            let result = (try? await TranslationService.shared.translate(req, engine: engine, hasNetworkAccess: access))?.0
            guard let self else { return }
            self.isTranslating = false
            // If translation failed, keep what was typed rather than losing it.
            finish(result ?? text)
        }
    }

    /// Inserts the waiting translation (tap-to-insert mode), or keeps it (live mode) and starts a new message.
    func insertTranslation() {
        guard !source.isEmpty else { return }
        commit()
    }

    /// Puts the original words into the field instead of the translation.
    func insertOriginal() {
        guard !source.isEmpty else { return }
        translateTask?.cancel()
        clearInserted()
        proxy?.insertText(source)
        resetComposition()
    }

    func discard() {
        translateTask?.cancel()
        clearInserted()
        resetComposition()
    }

    private func resetComposition() {
        source = ""
        translation = ""
        insertedText = ""
        isTranslating = false
        notice = nil
        updateAutoShift()
    }

    /// Called when the host app changes the text by itself (for example, after you tap Send in WhatsApp).
    func textDidChange() {
        guard translating, !insertedText.isEmpty else { return }
        let before = proxy?.documentContextBeforeInput ?? ""
        let after = proxy?.documentContextAfterInput ?? ""
        if before.isEmpty && after.isEmpty {
            // The field was cleared: the message was sent. Start fresh.
            translateTask?.cancel()
            source = ""
            translation = ""
            insertedText = ""
            isTranslating = false
            notice = nil
            shift = settings.autoCapitalize && KeyLayouts.hasCase(layout) ? .on : .off
        }
    }

    func setTranslating(_ on: Bool) {
        if !on, !source.isEmpty { commit() }
        settings.translateOn = on
        notice = nil
    }

    func selectInput(_ lang: Language) {
        if !source.isEmpty { commit() }
        if lang.code == settings.outputCode { settings.outputCode = settings.inputCode }
        settings.inputCode = lang.code
        settings.rememberPair()
        layer = .letters
        shift = KeyLayouts.hasCase(layout) && settings.autoCapitalize ? .on : .off
        panel = .keys
    }

    func selectOutput(_ lang: Language) {
        if lang.code == settings.inputCode, settings.output.canType { settings.inputCode = settings.outputCode }
        settings.outputCode = lang.code
        settings.rememberPair()
        panel = .keys
        if !source.isEmpty { scheduleTranslation(immediate: true) }
    }

    func selectTone(_ tone: Tone) {
        settings.tone = tone
        panel = .keys
        if !source.isEmpty { scheduleTranslation(immediate: true) }
    }

    func swapLanguages() {
        guard settings.canSwap else {
            notice = "\(settings.output.name) can be translated into, not typed here"
            return
        }
        if !source.isEmpty { commit() }
        settings.swap()
        layer = .letters
        shift = KeyLayouts.hasCase(layout) && settings.autoCapitalize ? .on : .off
        click()
    }

    // MARK: Reading what someone sent you

    /// Translates copied text (or the text already in the field) into your own language.
    func readClipboard() {
        guard hasFullAccess else {
            notice = "Turn on Full Access to translate copied text"
            return
        }
        let text = UIPasteboard.general.string ?? ""
        readIncoming(text.isEmpty ? (proxy?.selectedText ?? "") : text)
    }

    func readIncoming(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            notice = "Copy a message first, then tap Read"
            return
        }
        readerText = trimmed
        readerResult = ""
        readerBusy = true
        panel = .reader
        // Reverse direction: from their language into yours.
        let req = TranslationRequest(text: String(trimmed.prefix(2000)), source: settings.output, target: settings.input, tone: .natural)
        let engine = settings.engine, access = hasFullAccess
        Task { @MainActor [weak self] in
            var result = ""
            do { result = try await TranslationService.shared.translate(req, engine: engine, hasNetworkAccess: access).0 }
            catch { result = (error as? LocalizedError)?.errorDescription ?? "Couldn't translate" }
            self?.readerResult = result
            self?.readerBusy = false
        }
    }

    // MARK: Feedback

    func click() {
        if settings.haptics, hasFullAccess { feedback.impactOccurred(intensity: 0.6) }
        if settings.keySound, hasFullAccess { AudioServicesPlaySystemSound(1104) }
    }

    func prepareFeedback() { feedback.prepare() }
}
