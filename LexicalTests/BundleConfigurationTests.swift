import XCTest

#if os(iOS)
final class BundleConfigurationTests: XCTestCase {
    func testAppGroupContainerIsAvailable() {
        XCTAssertNotNil(
            FileManager.default.containerURL(
                forSecurityApplicationGroupIdentifier:
                    "group.com.lexical.Lexical"
            )
        )
    }

    func testPrivacyManifestIsBundled() {
        XCTAssertNotNil(
            Bundle.main.url(
                forResource: "PrivacyInfo",
                withExtension: "xcprivacy"
            )
        )
    }

    func testLexicalURLSchemeIsRegistered() throws {
        let urlTypes = try XCTUnwrap(
            Bundle.main.object(
                forInfoDictionaryKey: "CFBundleURLTypes"
            ) as? [[String: Any]]
        )
        let schemes = urlTypes
            .compactMap { $0["CFBundleURLSchemes"] as? [String] }
            .flatMap { $0 }

        XCTAssertTrue(schemes.contains("lexical"))
    }

    func testPrimaryAppIconIsRegistered() throws {
        let icons = try XCTUnwrap(
            Bundle.main.object(
                forInfoDictionaryKey: "CFBundleIcons"
            ) as? [String: Any]
        )

        XCTAssertNotNil(icons["CFBundlePrimaryIcon"])
    }
}
#endif
