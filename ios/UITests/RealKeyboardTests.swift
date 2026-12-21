import XCTest

/// Uses Lisan as the iPhone's keyboard, the way a person would. preview.yml switches the keyboard on in the simulator first.
/// The tests run in alphabetical order: Full Access is off until the second one allows it in Settings.
final class RealKeyboardTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app.launchArguments = ["-demo", "setup"]
        app.launch()
    }

    func test1TypesWithoutFullAccess() throws {
        let field = try openPractice()
        type("Hi you", in: app)
        expect(field, "Hi you")
        tap("Delete", in: app)
        expect(field, "Hi yo")
        try shoot("real-no-access")
    }

    func test2FullAccessIsWhereTheAppSaysItIs() throws {
        app.buttons["Open Settings"].tap()
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        // On an iPhone this opens Lisan's own page. The simulator can stop at the front page; from there it's Apps › Lisan.
        if !key("Keyboards", in: settings).waitForExistence(timeout: 6) {
            try find("Apps", in: settings).tap()
            try find("Lisan", in: settings).tap()
        }
        try shoot("settings-lisan")
        try find("Keyboards", in: settings).tap()
        let access = settings.switches["Allow Full Access"].firstMatch
        try require(access, "the Full Access switch", in: settings)
        try shoot("settings-keyboards")
        access.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        for owner in [settings, XCUIApplication(bundleIdentifier: "com.apple.springboard")] {
            let allow = owner.alerts.buttons["Allow"].firstMatch
            if allow.waitForExistence(timeout: 4) { allow.tap(); break }
        }
        try shoot("settings-allowed")
        settings.terminate()
    }

    func test3TranslatesWithFullAccess() throws {
        let field = try openPractice()
        type("Hi", in: app)
        try shoot("real-translating")
        expect(field, "‹Hi›")
        tap("Return", in: app)
        expect(field, "‹Hi›\n")
    }

    func test4WorksInMessages() throws {
        let messages = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        messages.launch()
        // Apple's welcome pages come first on a new iPhone.
        for _ in 0..<5 {
            let next = messages.buttons.matching(NSPredicate(format: "label IN {'OK', 'Continue', 'Not Now', 'Done'}")).firstMatch
            guard next.waitForExistence(timeout: 4) else { break }
            next.tap()
        }
        let chat = messages.cells.firstMatch
        try require(chat, "a conversation", in: messages)
        try shoot("messages-list")
        chat.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let field = messages.textFields["messageBodyField"].firstMatch
        try require(field, "the message box", in: messages)
        field.tap()
        try switchToLisan(in: messages)
        type("Are we still on for tonight", in: messages)
        tap("Numbers", in: messages)
        tap("?", in: messages)
        expect(field, "لسا موعدنا الليلة؟")
        tap("Letters", in: messages)
        try shoot("messages")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        try shoot("messages-landscape")
    }

    // MARK: Helpers

    private func openPractice() throws -> XCUIElement {
        let field = app.descendants(matching: .any)["practice"].firstMatch
        try require(field, "the practice field", in: app)
        field.tap()
        try switchToLisan(in: app)
        return field
    }

    /// iOS goes back to Apple's keyboard after Full Access changes; the globe brings Lisan up. Apple's space bar is called "space", ours "Space".
    private func switchToLisan(in place: XCUIApplication) throws {
        let space = key("Space", in: place), globe = place.buttons["Next keyboard"].firstMatch
        for _ in 0..<3 where !space.waitForExistence(timeout: 6) && globe.exists { globe.tap() }
        try require(space, "Lisan's keyboard", in: place)
    }

    private func key(_ label: String, in place: XCUIApplication) -> XCUIElement {
        place.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func find(_ label: String, in place: XCUIApplication) throws -> XCUIElement {
        let element = key(label, in: place)
        for _ in 0..<6 where !(element.waitForExistence(timeout: 2) && element.isHittable) { place.swipeUp() }
        try require(element, label, in: place)
        return element
    }

    private func tap(_ label: String, in place: XCUIApplication) {
        let key = key(label, in: place)
        XCTAssertTrue(key.waitForExistence(timeout: 4), "key \(label)")
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func type(_ text: String, in place: XCUIApplication) {
        for c in text { tap(c == " " ? "Space" : String(c), in: place) }
    }

    private func expect(_ field: XCUIElement, _ text: String) {
        let end = Date.now + 8
        while field.value as? String != text, Date.now < end { usleep(200_000) }
        if field.value as? String != text { try? shoot("problem-\(name.filter(\.isNumber))") }
        XCTAssertEqual(field.value as? String, text)
    }

    /// Fails with a picture and a description of the screen, since nobody is watching it.
    private func require(_ element: XCUIElement, _ what: String, in place: XCUIApplication) throws {
        guard !element.waitForExistence(timeout: 12) else { return }
        try shoot("problem-\(name.filter(\.isNumber))")
        try save(Data(place.debugDescription.utf8), "problem-\(name.filter(\.isNumber)).txt")
        XCTFail("couldn't find \(what)")
    }

    private func shoot(_ name: String) throws { try save(XCUIScreen.main.screenshot().pngRepresentation, name + ".png") }

    private func save(_ data: Data, _ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try data.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name))
    }
}
