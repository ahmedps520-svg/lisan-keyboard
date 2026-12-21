import SwiftUI
import XCTest

/// A text field that behaves like the one behind a keyboard, backed by a real UITextView.
@MainActor
private final class FakeField: NSObject, UITextDocumentProxy {
    let view = UITextView()
    var returnKeyType: UIReturnKeyType = .default
    var keyboardType: UIKeyboardType = .default

    var text: String { view.text }
    var documentContextBeforeInput: String? { (view.text as NSString).substring(to: view.selectedRange.location) }
    var documentContextAfterInput: String? { (view.text as NSString).substring(from: view.selectedRange.location) }
    var selectedText: String? { nil }
    var documentInputMode: UITextInputMode? { nil }
    var documentIdentifier: UUID { UUID() }
    func adjustTextPosition(byCharacterOffset offset: Int) { view.selectedRange.location += offset }
    func setMarkedText(_ markedText: String, selectedRange: NSRange) {}
    func unmarkText() {}
    var hasText: Bool { view.hasText }
    func insertText(_ text: String) { view.insertText(text) }
    func deleteBackward() { view.deleteBackward() }
}

@MainActor
final class KeyboardTests: XCTestCase {
    private var field: FakeField!
    private var model: KeyboardModel!

    override func setUp() async throws {
        Samples.start(pass: Samples.pass)
        let settings = LisanSettings(store: UserDefaults(suiteName: "tests")!)
        settings.inputCode = "en"
        settings.outputCode = "ar"
        settings.tone = .natural
        settings.insertMode = .live
        settings.engine = .smart
        settings.translateOn = true
        settings.materialID = "system"
        settings.recentPairs = ["en>ar", "ar>en", "en>fr"]
        field = FakeField()
        model = KeyboardModel(settings: settings)
        model.proxy = { [field] in field }
        model.hasFullAccess = true
        model.appear()
    }

    private func type(_ text: String) {
        for c in text { model.press(c == " " ? .space : .char(String(c))) }
    }

    private func wait(_ what: String, for condition: () -> Bool) async {
        for _ in 0..<60 where !condition() { try? await Task.sleep(for: .milliseconds(50)) }
        XCTAssertTrue(condition(), "\(what). Field: \(field.text), bar: \(model.source)")
    }

    // MARK: Layout

    func testArabicKeysMatchApples() {
        let view = KeySurfaceView(frame: CGRect(x: 0, y: 0, width: 402, height: 216))
        view.apply(KeySurfaceState(layout: .arabic))
        view.layoutIfNeeded()
        let onScreen = view.rows.map { row in row.sorted { $0.frame.minX < $1.frame.minX } }
        let letters = onScreen.map { $0.compactMap { cap -> String? in if case .char(let c) = cap.key.action { return c } else { return nil } } }
        XCTAssertEqual(letters[0].joined(separator: " "), "ض ص ث ق ف غ ع ه خ ح ج")
        XCTAssertEqual(letters[1].joined(separator: " "), "ش س ي ب ل ا ت ن م ك ة")
        XCTAssertEqual(letters[2].joined(separator: " "), "ء ظ ط ذ د ز ر و ى")
        XCTAssertEqual(onScreen[2].last?.key.action, .delete)
        XCTAssertEqual(onScreen[3].map(\.key.action), [.layer(.numbers), .emoji, .space, .char("\u{064B}"), .returnKey])
        for row in onScreen { XCTAssertEqual(row.last!.frame.maxX, 395.4, accuracy: 0.6) }
    }

    func testEveryLayoutFillsTheRowExactly() {
        for layout in [KeyLayout.latin, .arabic, .cyrillic] {
            for layer in [KeyLayer.letters, .numbers, .symbols] {
                for globe in [true, false] {
                    let rows = KeyLayouts.rows(layout: layout, layer: layer, globe: globe)
                    for (i, row) in rows.enumerated() {
                        let width = row.reduce(0) { $0 + $1.width + $1.before }
                        let expected = KeyLayouts.units(layout: layout, layer: layer) - (layout == .latin && layer == .letters && i == 1 ? 0.5 : 0)
                        XCTAssertEqual(width, expected, accuracy: 0.001, "\(layout) \(layer) row \(i)")
                    }
                }
            }
        }
    }

    // MARK: Deleting

    func testDeletePressesMatchARealTextField() {
        for text in ["hello", "مرحبا", "شكراً جزيلاً", "مُحَمَّد", "👨‍👩‍👧‍👦 ok", "🇸🇦🇸🇦", "café", "👍🏽", "❤️", "سلام\nعليكم"] {
            let view = UITextView()
            view.insertText(text)
            var presses = 0
            var copy = text
            while view.hasText, presses < 100 {
                view.deleteBackward()
                copy.pressDelete()
                presses += 1
                XCTAssertEqual(view.text, copy, "after \(presses) presses on \(text)")
            }
            XCTAssertEqual(text.deletePresses, presses, text)
        }
    }

    // MARK: Translating

    func testLiveTranslationReplacesItselfAndIsKeptOnReturn() async {
        type("Are we still on")
        await wait("first part") { field.text == "‹Are we still on›" }
        type(" for tonight?")
        await wait("whole message") { field.text == "لسا موعدنا الليلة؟" }
        model.press(.returnKey)
        XCTAssertEqual(field.text, "لسا موعدنا الليلة؟\n")
        XCTAssertEqual(model.source, "")
    }

    func testReturnRightAfterTypingStillSendsTheTranslation() async {
        type("Are we still on for tonight?")
        model.press(.returnKey)
        await wait("translated then sent") { field.text == "لسا موعدنا الليلة؟\n" }
    }

    func testTypingDuringTheLastTranslationIsNotLost() async {
        type("One")
        model.press(.returnKey)
        type("two")
        await wait("both messages") { field.text.lowercased() == "‹one›\n‹two›" }
    }

    func testTextAroundTheTranslationIsLeftAlone() async {
        field.insertText("مُحَمَّد: ")
        type("hello there")
        await wait("translated") { field.text == "مُحَمَّد: ‹Hello there›" }
        for _ in 0..<11 { model.press(.delete) }
        await wait("only the translation was removed") { field.text == "مُحَمَّد: " }
    }

    func testOriginalWordsCanBePutBack() async {
        type("hello")
        await wait("translated") { field.text == "‹Hello›" }
        model.insertOriginal()
        XCTAssertEqual(field.text, "Hello")
    }

    func testSendingFromTheAppStartsANewMessage() async {
        type("hello")
        await wait("translated") { field.text == "‹Hello›" }
        field.view.text = ""
        model.textDidChange()
        XCTAssertEqual(model.source, "")
    }

    func testWithoutAPassTheKeyboardStillTypes() {
        PassStore.shared.adopt(nil)
        type("hello there")
        XCTAssertEqual(field.text, "Hello there")
        XCTAssertFalse(model.translating)
    }

    func testAPassThatEndsMidMessageLosesNothing() async {
        type("hel")
        PassStore.shared.adopt(nil)
        await wait("typed words are in the field") { field.text == "Hel" && model.source.isEmpty }
        type("lo")
        XCTAssertEqual(field.text, "Hello")
    }

    func testEmailFieldsGetExactlyWhatWasTyped() {
        field.keyboardType = .emailAddress
        model.textDidChange()
        type("a@b.co")
        XCTAssertEqual(field.text, "a@b.co")
    }

    // MARK: Passes

    func testPassDates() {
        let end = Date(timeIntervalSince1970: 1_000_000)
        var subscription = Pass(signed: "s", product: Plan.monthly.rawValue, endsAt: end)
        XCTAssertFalse(subscription.isOver(at: end + 60), "it may have renewed without this iPhone knowing")
        subscription.checkedAt = end + 30
        XCTAssertTrue(subscription.isOver(at: end + 60))
        XCTAssertTrue(Pass(signed: "s", product: Plan.threeDays.rawValue, endsAt: end).isOver(at: end))
    }

    func testDailyAllowanceStartsAgainAtMidnightInRiyadh() {
        let before = ISO8601DateFormatter().date(from: "2026-12-21T20:59:00Z")!, after = before + 120
        let monthly = Pass(signed: "s", product: Plan.monthly.rawValue, endsAt: after + 9e6, used: 1, checkedAt: before)
        XCTAssertEqual(monthly.used(at: before + 30), 1)
        XCTAssertEqual(monthly.used(at: after), 0)
        let threeDays = Pass(signed: "s", product: Plan.threeDays.rawValue, endsAt: after + 9e6, used: 1, checkedAt: before)
        XCTAssertEqual(threeDays.used(at: after), 1)
    }

    // MARK: Pictures

    func testPictures() async throws {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { throw XCTSkip("no folder for pictures") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let size = CGSize(width: 402, height: 268 + 12)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: CGPoint(x: 0, y: 200), size: size)
        window.isHidden = false

        func shoot(_ name: String, dark: Bool = true, prepare: (KeySurfaceView) -> Void = { _ in }) async throws {
            let root = KeyboardRootView(model: model, settings: model.settings, passes: .shared)
                .padding(.vertical, 6)
                .background(dark ? Color(white: 0.13) : Color(red: 0.82, green: 0.83, blue: 0.86))
            window.overrideUserInterfaceStyle = dark ? .dark : .light
            let host = UIHostingController(rootView: root)
            host.safeAreaRegions = []
            window.rootViewController = host
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(500))
            if let keys = surface(in: window) { prepare(keys) }
            try await Task.sleep(for: .milliseconds(80))
            let image = UIGraphicsImageRenderer(size: size).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
            try XCTUnwrap(image.pngData()).write(to: URL(fileURLWithPath: folder).appendingPathComponent("keys-\(name).png"))
        }

        model.settings.outputCode = "ar-SA"
        try await shoot("english-dark")
        try await shoot("english-light", dark: false)
        type("I'll be ten minutes late, order without me")
        await wait("translated") { !model.isWorking }
        try await shoot("typing-live", dark: false)
        model.insertOriginal()
        model.settings.insertMode = .preview
        type("Are we still on for tonight?")
        await wait("translated") { !model.isWorking }
        try await shoot("typing-tap")
        model.insertOriginal()

        model.swapLanguages()
        try await shoot("arabic-dark")
        try await shoot("arabic-light", dark: false)
        try await shoot("arabic-pressed") { $0.demonstrate("ع") }
        model.press(.layer(.numbers))
        try await shoot("arabic-numbers")
        model.press(.layer(.letters))
        for material in Materials.all.dropFirst() {
            model.settings.materialID = material.id
            field.returnKeyType = .send
            model.fieldChanged()
            try await shoot("material-\(material.id)")
        }
        model.settings.materialID = "system"
        for (name, panel) in [("languages", KeyboardPanel.outputLanguages), ("tones", .tones), ("emoji", .emoji)] {
            model.panel = panel
            try await shoot("panel-\(name)")
        }
        model.panel = .keys
        PassStore.shared.adopt(nil)
        try await shoot("locked")
    }

    private func surface(in view: UIView) -> KeySurfaceView? {
        (view as? KeySurfaceView) ?? view.subviews.lazy.compactMap { self.surface(in: $0) }.first
    }
}
