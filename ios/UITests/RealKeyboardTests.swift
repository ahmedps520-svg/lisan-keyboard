import XCTest

/// Uses Lisan as the iPhone's keyboard, the way a person would. preview.yml switches it on in the simulator first.
final class RealKeyboardTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-demo", "setup"]
        app.launch()
    }

    func testWithoutFullAccessItTypes() throws {
        let field = try openKeyboard("no-access")
        tap("H"); tap("i"); tap("Space"); tap("y"); tap("o"); tap("u")
        try shoot("real-no-access")
        XCTAssertEqual(field.value as? String, "Hi you")
        tap("Delete")
        XCTAssertEqual(field.value as? String, "Hi yo")
    }

    func testWithFullAccessItTranslates() throws {
        let field = try openKeyboard("full-access")
        tap("H"); tap("i")
        let translated = expectation(for: NSPredicate(format: "value == '‹Hi›'"), evaluatedWith: field)
        wait(for: [translated], timeout: 8)
        try shoot("real-translated")
        tap("Return")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        try shoot("real-landscape")
        XCUIDevice.shared.orientation = .portrait
    }

    private func openKeyboard(_ name: String) throws -> XCUIElement {
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Type something'")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 15), "the practice field")
        field.tap()
        let space = key("Space")
        if !space.waitForExistence(timeout: 12) {
            try shoot("real-\(name)-missing")
            XCTFail("Lisan's keyboard didn't open:\n\(app.debugDescription)")
        }
        return field
    }

    private func key(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    private func tap(_ label: String) {
        let key = key(label)
        XCTAssertTrue(key.waitForExistence(timeout: 4), "key \(label)")
        key.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func shoot(_ name: String) throws {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }
}
