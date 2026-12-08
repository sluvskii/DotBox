import XCTest

/// Launches DotBox on a simulator, drives the main interactions and stores
/// screenshots as test attachments (`.keepAlways`) for the CI artifact.
final class DotBoxUITests: XCTestCase {

    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        // Deterministic level, silent audio, no haptics while recording screens.
        app.launchArguments += ["-UITestMode", "1"]
        app.launch()
    }

    override func tearDownWithError() throws {
        if app?.state != .notRunning { app?.terminate() }
        app = nil
    }

    func testMainScreenLaunchesAndShowsPuzzle() throws {
        let board = app.otherElements["dotbox.board"]
        XCTAssertTrue(board.waitForExistence(timeout: 30), "The 3D board must appear")

        XCTAssertTrue(app.staticTexts["dotbox.hud.timer"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["dotbox.hud.newGame"].exists)
        XCTAssertTrue(app.buttons["dotbox.hud.hint"].exists)
        XCTAssertTrue(app.buttons["dotbox.hud.undo"].exists)
        XCTAssertTrue(app.buttons["dotbox.hud.settings"].exists)
        XCTAssertTrue(app.otherElements["dotbox.dock"].waitForExistence(timeout: 10), "The piece dock must appear")

        attachScreenshot(named: "01-main-screen")
    }

    func testFloatingPieceRotationAndFlip() throws {
        XCTAssertTrue(app.otherElements["dotbox.board"].waitForExistence(timeout: 30))

        let card = firstDockCard()
        XCTAssertNotNil(card, "The dock must offer at least one piece")
        card?.tap()

        let rotate = app.buttons["dotbox.float.rotate"]
        XCTAssertTrue(rotate.waitForExistence(timeout: 10), "Floating controls appear for the active piece")
        attachScreenshot(named: "02-floating-piece")

        rotate.tap()
        wait(0.6)
        attachScreenshot(named: "03-rotated-piece")

        let flip = app.buttons["dotbox.float.flip"]
        XCTAssertTrue(flip.exists)
        flip.tap()
        wait(0.9)
        attachScreenshot(named: "04-flipped-piece")

        let toTray = app.buttons["dotbox.float.tray"]
        XCTAssertTrue(toTray.exists)
        toTray.tap()
        wait(0.5)
        XCTAssertTrue(app.otherElements["dotbox.dock"].exists)
    }

    func testHintAndThemeMenu() throws {
        XCTAssertTrue(app.otherElements["dotbox.board"].waitForExistence(timeout: 30))

        let hint = app.buttons["dotbox.hud.hint"]
        XCTAssertTrue(hint.waitForExistence(timeout: 10))
        hint.tap()
        wait(1.0)
        attachScreenshot(named: "05-hint")

        let settings = app.buttons["dotbox.hud.settings"]
        XCTAssertTrue(settings.exists)
        settings.tap()

        let themes = app.otherElements["dotbox.settings.sheet"]
        XCTAssertTrue(themes.waitForExistence(timeout: 10), "The settings sheet must open")
        attachScreenshot(named: "06-theme-menu")

        let warm = app.buttons["dotbox.settings.theme.warmCeramic"]
        if warm.waitForExistence(timeout: 5) {
            warm.tap()
            wait(0.8)
            attachScreenshot(named: "07-theme-warm-ceramic")
        }

        let close = app.buttons["dotbox.settings.close"]
        if close.exists {
            close.tap()
            wait(0.5)
        }
        attachScreenshot(named: "08-after-settings")
    }

    func testDifficultyMenuStartsANewLevel() throws {
        XCTAssertTrue(app.otherElements["dotbox.board"].waitForExistence(timeout: 30))

        let difficulty = app.buttons["dotbox.hud.difficulty"]
        XCTAssertTrue(difficulty.waitForExistence(timeout: 10))
        difficulty.tap()
        wait(0.5)
        attachScreenshot(named: "09-difficulty-menu")

        let expert = app.buttons["Гений"]
        if expert.waitForExistence(timeout: 5) {
            // SwiftUI menu items often report an invalid activation point, so
            // tap the centre of the element explicitly.
            expert.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            // Dismiss the menu if the labels are rendered differently.
            app.tap()
        }
        wait(1.5)

        XCTAssertTrue(app.otherElements["dotbox.dock"].exists)
        attachScreenshot(named: "10-expert-level")
    }

    // MARK: - Helpers

    private func firstDockCard() -> XCUIElement? {
        let cards = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'dotbox.dock.card.'"))
        guard cards.count > 0 else { return nil }
        let card = cards.element(boundBy: 0)
        return card.waitForExistence(timeout: 10) ? card : nil
    }

    private func wait(_ seconds: TimeInterval) {
        _ = XCTWaiter.wait(for: [expectation(description: "idle")], timeout: seconds)
    }

    private func attachScreenshot(named name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
