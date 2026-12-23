// swift-tools-version: 5.9
import PackageDescription
import Foundation

let packageRootPath = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path

let package = Package(
    name: "Lexical",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Lexical", targets: ["Lexical"])
    ],
    targets: [
        .target(
            name: "LexicalCore",
            path: "LexicalCore",
            exclude: [
                "DesignSystem/LiquidGlassShader.metal"
            ],
            resources: [
                .process("Resources/Localizable.xcstrings")
            ]
        ),
        .executableTarget(
            name: "Lexical",
            dependencies: ["LexicalCore"],
            path: "Lexical",
            exclude: [
                "Assets.xcassets",
                "Info.plist",
                "Lexical.entitlements",
                "Lexical.Release.entitlements",
                "Resources/StoreKit/Lexical.storekit"
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy"),
                .process("Resources/ArticleTemplateBank.json"),
                .process("Resources/Seeds/seed_data.json"),
                .process("Resources/Seeds/roots.json"),
                .process("Resources/Icons/Tab"),
                .process("Resources/Icons/Settings"),
                .process("Resources/Localizable.xcstrings"),
                .process("Resources/Acknowledgements.plist")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "\(packageRootPath)/Lexical/Info.plist"
                ], .when(platforms: [.iOS]))
            ]
        ),
        .executableTarget(
            name: "LexicalWidget",
            dependencies: ["LexicalCore"],
            path: "LexicalWidget",
            exclude: [
                "Info.plist",
                "LexicalWidget.entitlements"
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy"),
                .process("Localizable.xcstrings")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-e", "_NSExtensionMain", // Extension entry point
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "\(packageRootPath)/LexicalWidget/Info.plist"
                ], .when(platforms: [.iOS]))
            ]
        ),
        .testTarget(
            name: "LexicalCoreTests",
            dependencies: ["LexicalCore"],
            path: "LexicalCoreTests",
            // Read by path (#filePath) so the iOS-hosted test bundle shares it.
            exclude: ["Fixtures/fsrs45_golden_vectors.json"]
        ),
        .testTarget(
            name: "LexicalTests",
            dependencies: ["Lexical", "LexicalCore"],
            path: "LexicalTests"
        ),
        .executableTarget(
            name: "Seeder",
            dependencies: ["LexicalCore"],
            path: "Seeder"
        )

    ]
)
