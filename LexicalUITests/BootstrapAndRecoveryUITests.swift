import XCTest

final class BootstrapAndRecoveryUITests: XCTestCase {
    func testSimulatedStorageFailurePresentsRecoveryWithConfirmedReset() {
        let app = XCUIApplication()
        app.launchArguments += ["-lexical-simulate-storage-failure"]
        app.launch()

        XCTAssertTrue(
            app.staticTexts["Storage Recovery"].waitForExistence(timeout: 15),
            "the failed store must present recovery UI, never a silent fallback"
        )

        let resetButton = app.buttons["recovery.resetButton"]
        XCTAssertTrue(resetButton.waitForExistence(timeout: 5))
        resetButton.tap()

        // Tapping reset must never destroy data directly: an explicit
        // confirmation action has to appear first.
        XCTAssertTrue(
            app.buttons["Back Up and Reset"].waitForExistence(timeout: 5),
            "reset requires explicit confirmation"
        )

        XCTAssertTrue(
            app.staticTexts["Storage Recovery"].exists,
            "recovery state is unchanged until the user confirms"
        )
    }
}
