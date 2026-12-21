import UIKit
import SwiftUI
import AudioToolbox

enum KeyboardPanel: Equatable {
    case keys
    case inputLanguages
    case outputLanguages
    case tones
    case emoji
    case reader   // shows a translation of copied or selected text
}

/// The keyboard's brain: what's been typed, its translation, and how it gets into the text field.
@MainActor
final class KeyboardModel: ObservableObject {
    let settings: LisanSettings
    let passes: PassStore
    /// The text field being typed in.
    var proxy: () -> UITextDocumentProxy? = { nil }

    // What the user typed in their own language, and its translation.
    @Published private(set) var source = ""
    @Published private(set) var translation = ""
    @Published private(set) var isWorking = false
    @Published private(set) var notice: String?

    @Published private(set) var layer: KeyLayer = .letters
    @Published private(set) var shift: ShiftState = .on
    @Published var panel: KeyboardPanel = .keys
    @Published private(set) var readerText = ""
    @Published private(set) var readerResult = ""
    @Published private(set) var readerBusy = false

    @Published var hasFullAccess = false
    @Published var needsGlobe = false
    @Published private(set) var returnTitle: String?
    /// Email, web address and number fields want exactly what's typed.
    @Published private(set) var fieldTakesPlainText = false

    /// The translation currently sitting in the text field (live mode), so it can be replaced as it improves.
    private var insertedText = ""
    /// Counts messages, so an answer that arrives after its message was sent is ignored.
    private var message = 0
    private var translated: TranslationRequest?
    private var pause: Task<Void, Never>?
    private var running = false
    private var wanted = false
    private var noticeTimer: Task<Void, Never>?
    private var lastShiftTap = Date.distantPast
    private var lastSpaceTap = Date.distantPast
    private let feedback = UIImpactFeedbackGenerator(style: .light)

    init(settings: LisanSettings, passes: PassStore? = nil) {
        self.settings = settings
        self.passes = passes ?? .shared
    }

    var layout: KeyLayout { settings.input.layout ?? .latin }
    var canTranslate: Bool { hasFullAccess && passes.isUnlocked }
    var translating: Bool { settings.translateOn && canTranslate && !fieldTakesPlainText }

    var keys: KeySurfaceState {
        KeySurfaceState(layout: layout, layer: layer, shift: shift, globe: needsGlobe, returnTitle: returnTitle,
                        badge: layout == .arabic && settings.input.name.contains("Arabic") ? "ع" : settings.input.badge,
                        material: settings.material, canMoveCursor: source.isEmpty)
    }

    // MARK: Appearing

    func appear() {
        settings.reload()
        passes.reload()
        panel = .keys
        feedback.prepare()
        fieldChanged()
        // The keyboard may come back to a different field from the one the message was started in.
        if !insertedText.isEmpty, !fieldEndsWithInserted() { startFresh() }
        if hasFullAccess, let pass = passes.pass, pass.checkedAt.map({ $0 < .now - 3600 }) ?? true {
            Task { await TranslationService.shared.check(pass) }
        }
    }

    /// Adapts to the field: its return key, and whether it's for numbers or addresses.
    func fieldChanged() {
        guard let proxy = proxy() else { return }
        let type = proxy.keyboardType ?? .default
        let numbers = [.numberPad, .decimalPad, .numbersAndPunctuation, .asciiCapableNumberPad].contains(type)
        let plain = numbers || [.emailAddress, .URL].contains(type)
        if plain != fieldTakesPlainText {
            fieldTakesPlainText = plain
            layer = numbers ? .numbers : .letters
        }
        returnTitle = Self.title(for: proxy.returnKeyType ?? .default, layout: layout)
        updateAutoShift()
    }

    private static func title(for type: UIReturnKeyType, layout: KeyLayout) -> String? {
        let arabic = layout == .arabic
        switch type {
        case .send: return arabic ? "إرسال" : "send"
        case .search, .google, .yahoo: return arabic ? "بحث" : "search"
        case .go: return arabic ? "انتقال" : "go"
        case .done: return arabic ? "تم" : "done"
        case .next: return arabic ? "التالي" : "next"
        case .join: return arabic ? "انضمام" : "join"
        case .continue: return arabic ? "متابعة" : "continue"
        default: return nil
        }
    }

    // MARK: Keys

    func press(_ action: KeyAction) {
        switch action {
        case .char(let c): type(keys.display(c))
        case .shift: toggleShift()
        case .delete: delete()
        case .deleteWord: deleteWord()
        case .space: space()
        case .returnKey: commit(then: "\n")
        case .layer(let l): layer = l
        case .emoji: panel = .emoji
        case .globe: break
        }
    }

    func type(_ s: String) {
        if translating {
            source += s
            sourceChanged()
        } else {
            proxy()?.insertText(s)
        }
        if shift == .on { shift = .off }
        if layer != .letters, s == "'", !fieldTakesPlainText { layer = .letters }
    }

    private func toggleShift() {
        let now = Date()
        if now.timeIntervalSince(lastShiftTap) < 0.3 {
            shift = .locked
        } else {
            shift = shift == .off ? .on : .off
        }
        lastShiftTap = now
    }

    func delete() {
        if source.isEmpty {
            proxy()?.deleteBackward()
        } else {
            source.pressDelete()
            sourceChanged()
        }
        updateAutoShift()
    }

    private func deleteWord() {
        if source.isEmpty {
            let presses = (proxy()?.documentContextBeforeInput ?? "").lastWord.deletePresses
            for _ in 0..<max(presses, 1) { proxy()?.deleteBackward() }
        } else {
            source.removeLast(source.lastWord.count)
            sourceChanged()
        }
        updateAutoShift()
    }

    private func space() {
        let now = Date()
        let double = settings.doubleSpacePeriod && now.timeIntervalSince(lastSpaceTap) < 0.35 && endsWithWordAndSpace
        lastSpaceTap = double ? .distantPast : now
        if translating {
            if double { source.removeLast() }
            source += double ? ". " : " "
            sourceChanged(wordFinished: true)
        } else {
            if double { proxy()?.deleteBackward() }
            proxy()?.insertText(double ? ". " : " ")
        }
        if layer != .letters, !fieldTakesPlainText { layer = .letters }
        updateAutoShift()
    }

    private var textBefore: String { translating ? source : (proxy()?.documentContextBeforeInput ?? "") }

    private var endsWithWordAndSpace: Bool {
        let end = textBefore.suffix(2)
        guard end.count == 2, end.last == " ", let c = end.first else { return false }
        return c.isLetter || c.isNumber
    }

    func moveCursor(by offset: Int) {
        // Dragging right always moves right on screen, also in Arabic.
        let before = proxy()?.documentContextBeforeInput ?? "", after = proxy()?.documentContextAfterInput ?? ""
        let rtl = (before + after).first(where: \.isLetter)?.unicodeScalars.first.map { (0x0590..<0x0900).contains($0.value) } ?? false
        proxy()?.adjustTextPosition(byCharacterOffset: rtl ? -offset : offset)
    }

    private func updateAutoShift() {
        guard settings.autoCapitalize, !fieldTakesPlainText, KeyLayouts.hasCase(layout), shift != .locked else {
            if !KeyLayouts.hasCase(layout) || (fieldTakesPlainText && shift == .on) { shift = .off }
            return
        }
        let text = textBefore, trimmed = text.trimmingCharacters(in: .whitespaces)
        let sentenceEnded = trimmed.last.map { ".!?\n".contains($0) } ?? true
        shift = sentenceEnded && (trimmed.isEmpty || text.last?.isWhitespace == true) ? .on : .off
    }

    // MARK: Translating while typing

    private var request: TranslationRequest {
        TranslationRequest(text: source, source: settings.input, target: settings.output, tone: settings.tone)
    }

    /// Waits for a short pause so we don't translate every letter. A finished word doesn't wait as long.
    private func sourceChanged(wordFinished: Bool = false) {
        pause?.cancel()
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            clearInserted()
            translation = ""
            translated = nil
            isWorking = false
            return
        }
        isWorking = true
        pause = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(wordFinished ? 100 : 320))
            if !Task.isCancelled { self?.translateLatest() }
        }
    }

    /// One request at a time. If more was typed while it ran, the newest text goes next,
    /// so the translation keeps growing while you type instead of waiting for you to stop.
    private func translateLatest() {
        guard !running else { wanted = true; return }
        let asked = request, message = self.message
        running = true
        wanted = false
        Task {
            var failure: TranslationError?
            do {
                let result = try await TranslationService.shared.translate(asked, engine: settings.engine, hasNetworkAccess: hasFullAccess)
                if message == self.message, !source.isEmpty {
                    translation = result.text
                    translated = asked
                    if settings.insertMode == .live { writeLive(result.text) }
                }
            } catch {
                failure = error as? TranslationError ?? .failed
            }
            running = false
            if message == self.message, !source.isEmpty {
                if let failure { self.failed(failure) }
                isWorking = failure == nil && translated != request
            }
            if wanted, !source.isEmpty { translateLatest() }
        }
    }

    private func failed(_ error: TranslationError) {
        show(error.localizedDescription)
        // Translation can't continue, so nothing typed may stay behind in the bar.
        if error.stopsTranslating { insertOriginal() }
    }

    /// Updates the translation already in the field, touching only the part that changed.
    private func writeLive(_ text: String) {
        guard let proxy = proxy() else { return }
        var kept = 0
        if !insertedText.isEmpty, fieldEndsWithInserted() {
            kept = zip(insertedText, text).prefix { $0 == $1 }.count
            for _ in 0..<insertedText.dropFirst(kept).deletePresses { proxy.deleteBackward() }
        }
        if kept < text.count { proxy.insertText(String(text.dropFirst(kept))) }
        insertedText = text
    }

    private func fieldEndsWithInserted() -> Bool {
        let before = proxy()?.documentContextBeforeInput ?? ""
        let n = min(before.count, insertedText.count)
        return n > 0 && before.suffix(n) == insertedText.suffix(n)
    }

    private func clearInserted() {
        if !insertedText.isEmpty, fieldEndsWithInserted() {
            for _ in 0..<insertedText.deletePresses { proxy()?.deleteBackward() }
        }
        insertedText = ""
    }

    // MARK: Finishing a message

    /// Makes sure the final translation is in the field, adds `extra`, and starts a new message.
    func commit(then extra: String = "") {
        guard !source.isEmpty else {
            if !extra.isEmpty { proxy()?.insertText(extra) }
            updateAutoShift()
            return
        }
        pause?.cancel()
        let asked = request, message = self.message
        if translated == asked {
            finish(translation, of: asked.text, then: extra)
            return
        }
        isWorking = true
        Task {
            let result = try? await TranslationService.shared.translate(asked, engine: settings.engine, hasNetworkAccess: hasFullAccess)
            guard message == self.message else { return }
            // If translation failed, keep what was typed rather than losing it.
            finish(result?.text ?? asked.text, of: asked.text, then: extra)
        }
    }

    private func finish(_ text: String, of original: String, then extra: String) {
        // Anything typed while the last translation was on its way starts the next message.
        let next = source.hasPrefix(original) ? String(source.dropFirst(original.count)) : ""
        if settings.insertMode == .live { writeLive(text) } else { proxy()?.insertText(text) }
        if !extra.isEmpty { proxy()?.insertText(extra) }
        startFresh()
        if !next.isEmpty {
            source = next
            sourceChanged()
        }
    }

    /// Puts the original words into the field instead of the translation.
    func insertOriginal() {
        guard !source.isEmpty else { return }
        clearInserted()
        proxy()?.insertText(source)
        startFresh()
    }

    private func startFresh() {
        message += 1
        pause?.cancel()
        source = ""
        translation = ""
        translated = nil
        insertedText = ""
        isWorking = false
        updateAutoShift()
    }

    /// Called when the text in the field changes, also by the app itself.
    func textDidChange() {
        let field = proxy()
        if !insertedText.isEmpty, (field?.documentContextBeforeInput ?? "").isEmpty, (field?.documentContextAfterInput ?? "").isEmpty {
            // The field was cleared: the message was sent.
            startFresh()
        }
        fieldChanged()
    }

    // MARK: Choices

    func toggleTranslating() {
        if translating { commit() }
        settings.translateOn.toggle()
        updateAutoShift()
    }

    func select(_ language: Language, asInput: Bool) {
        // Choosing the language you're typing in as the output swaps the two, which also changes the keys.
        if asInput || language.code == settings.inputCode {
            changeInput { settings.choose(language, asInput: asInput) }
        } else {
            settings.choose(language, asInput: false)
            retranslate()
        }
        panel = .keys
    }

    func select(pair: (Language, Language)) {
        changeInput {
            settings.inputCode = pair.0.code
            settings.outputCode = pair.1.code
            settings.rememberPair()
        }
        panel = .keys
    }

    func select(_ tone: Tone) {
        settings.tone = tone
        panel = .keys
        retranslate()
    }

    func swapLanguages() {
        guard settings.canSwap else {
            show("\(settings.output.name) can't be typed here yet")
            return
        }
        changeInput { settings.swap() }
    }

    private func changeInput(_ change: () -> Void) {
        if !source.isEmpty { commit() }
        change()
        layer = .letters
        fieldChanged()
    }

    private func retranslate() {
        guard !source.isEmpty else { return }
        isWorking = true
        translateLatest()
    }

    // MARK: Reading what someone sent you

    /// Translates copied or selected text into your own language.
    func readClipboard() {
        let text = (proxy()?.selectedText ?? UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            show("Copy their message first, then tap this again")
            return
        }
        readerText = text
        readerResult = ""
        readerBusy = true
        panel = .reader
        let req = TranslationRequest(text: String(text.prefix(2000)), source: settings.output, target: settings.input, tone: .natural)
        Task {
            do {
                readerResult = try await TranslationService.shared.translate(req, engine: settings.engine, hasNetworkAccess: hasFullAccess).text
            } catch {
                readerResult = error.localizedDescription
            }
            readerBusy = false
        }
    }

    func copyReaderResult() {
        UIPasteboard.general.string = readerResult
        show("Copied")
        panel = .keys
    }

    // MARK: Feedback

    func show(_ text: String) {
        notice = text
        noticeTimer?.cancel()
        noticeTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { self?.notice = nil }
        }
    }

    func click() {
        guard hasFullAccess else { return }
        if settings.haptics { feedback.impactOccurred(intensity: 0.65); feedback.prepare() }
        if settings.keySound { AudioServicesPlaySystemSound(1104) }
    }
}
