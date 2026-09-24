import SwiftUI
import XCTest
import LexicalCore
@testable import Lexical

final class SettingsNavigationTests: XCTestCase {
    func testEveryProfileRowHasATypedDestination() {
        XCTAssertEqual(SettingsDestination.allCases, [.interests, .widgets, .library, .acknowledgements])
        for destination in SettingsDestination.allCases {
            XCTAssertFalse(destination.title.isEmpty)
            XCTAssertTrue(destination.accessibilityIdentifier.hasPrefix("settings.destination."))
        }
        XCTAssertEqual(SettingsDestination.library.title, "Acquired Words")
        XCTAssertEqual(SettingsDestination.widgets.title, "Widgets")
    }

    #if canImport(UIKit)
    /// The app bundle ships the data-source notices Settings lists.
    func testAcknowledgementsShipInTheAppBundle() {
        let ids = AcknowledgementsView.load().map(\.id)
        XCTAssertEqual(Set(ids), ["wiktionary", "tatoeba", "norvig"])
    }
    #endif

    func testAppearancePreferenceMapsToColorScheme() {
        XCTAssertNil(AppearancePreference.system.colorScheme, "System follows the device")
        XCTAssertEqual(AppearancePreference.light.colorScheme, .light)
        XCTAssertEqual(AppearancePreference.dark.colorScheme, .dark)
        XCTAssertEqual(AppearancePreference.allCases.map(\.title), ["System", "Light", "Dark"])
    }

    func testWidgetHelpDescribesAddingNotEditingTheHomeScreen() {
        XCTAssertEqual(WidgetHelpView.steps.count, 4)
        XCTAssertTrue(WidgetHelpView.steps.first?.contains("Home Screen") == true)
    }
}
