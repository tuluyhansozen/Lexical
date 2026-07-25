import XCTest

final class LexicalUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testAppLaunches() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests",
            "--lexical-e2e-no-bootstrap"
        ]
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 10),
            "Lexical should reach the foreground during the UI smoke test."
        )
    }
}
