import XCTest

final class SettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testProfileRowsPushRealDestinationsAndProfileIsLocal() {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding"]
        app.launch()
        app.buttons["tab.profile"].tap()

        let kind = app.staticTexts["settings.profileKind"]
        XCTAssertTrue(kind.waitForExistence(timeout: 10))
        XCTAssertEqual(kind.label, "Local profile")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "@icloud.com")).firstMatch.exists,
                       "no fabricated email")

        push(app, row: "settings.destination.interests", expecting: "Manage Interests")
        push(app, row: "settings.destination.widgets", expecting: "Widgets")
        XCTAssertTrue(app.staticTexts["Add the widget"].exists)
        pop(app, from: "Widgets")
        push(app, row: "settings.destination.library", expecting: "Acquired Words")
        XCTAssertTrue(app.segmentedControls["library.segment"].exists || app.otherElements["library.segment"].exists)
        pop(app, from: "Acquired Words")
        push(app, row: "settings.destination.acknowledgements", expecting: "Acknowledgements")
        for source in ["wiktionary", "tatoeba", "norvig"] {
            XCTAssertTrue(app.descendants(matching: .any)["acknowledgements.\(source)"].waitForExistence(timeout: 5),
                          "\(source) notice ships in Settings")
        }
    }

    /// Scrolls the row into view and pushes; a tap that lands while the
    /// scroll settles can be dropped, so one retry is allowed.
    private func push(_ app: XCUIApplication, row id: String, expecting title: String) {
        let row = app.buttons[id]
        XCTAssertTrue(row.waitForExistence(timeout: 10), id)
        if !row.isHittable { app.swipeUp() }
        row.tap()
        if !app.navigationBars[title].waitForExistence(timeout: 5) {
            row.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), "\(id) must push \(title)")
        }
        if title == "Manage Interests" { pop(app, from: title) }
    }

    private func pop(_ app: XCUIApplication, from title: String) {
        app.navigationBars[title].buttons.element(boundBy: 0).tap()
        let backOnProfile = app.staticTexts["settings.profileKind"].waitForExistence(timeout: 10)
            || app.buttons["settings.destination.widgets"].waitForExistence(timeout: 5)
        XCTAssertTrue(backOnProfile)
    }
}
