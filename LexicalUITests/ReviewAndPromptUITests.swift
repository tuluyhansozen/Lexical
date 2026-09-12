import XCTest

final class ReviewAndPromptUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testCheckJudgesInputAndRevealIsSeparate() {
        let app = launchPrompt()
        let feedback = app.staticTexts["prompt.answerFeedback"]
        let check = app.buttons["prompt.checkButton"]

        check.tap()
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertTrue(feedback.label.contains("Type an answer"), "empty input is a validation message, not a reveal")
        XCTAssertFalse(app.buttons["prompt.gradeGood"].isEnabled, "Check never reveals")

        let input = app.textFields["prompt.input"]
        input.tap()
        input.typeText("banana\n")
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertTrue(feedback.label.hasPrefix("Not quite"), feedback.label)

        input.tap()
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "spec\n")
        XCTAssertTrue(feedback.waitForExistence(timeout: 5))
        XCTAssertTrue(feedback.label.hasPrefix("Correct"), feedback.label)
        XCTAssertFalse(app.buttons["prompt.gradeGood"].isEnabled, "a correct answer still needs an explicit reveal")

        app.buttons["prompt.revealButton"].tap()
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["prompt.gradeGood"].isEnabled)
    }

    func testRemoveRequiresConfirmationAndCanBeUndone() {
        let app = launchPrompt()
        app.buttons["prompt.revealButton"].tap()
        let remove = app.buttons["prompt.removeButton"]
        XCTAssertTrue(remove.waitForExistence(timeout: 5))

        remove.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 5), "removal asks first")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(remove.waitForExistence(timeout: 5), "cancel keeps the card")

        remove.tap()
        app.alerts.buttons["Remove"].tap()
        let undo = app.buttons["prompt.undoButton"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "removal offers undo")
        undo.tap()
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 5), "undo restores the card")
    }

    private func launchPrompt() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-e2e-pending-prompt"
        ]
        app.launch()
        XCTAssertTrue(app.buttons["prompt.checkButton"].waitForExistence(timeout: 15))
        return app
    }
}
