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
            resources: [
                .process("Resources/Localizable.xcstrings")
            ]
        ),
        .executableTarget(
            name: "Lexical",
            dependencies: ["LexicalCore"],
            exclude: [
                "SupportingFiles",
                "Resources/Assets.xcassets",
                "Resources/StoreKit/Lexical.storekit"
            ],
            resources: [
                .process("Resources/PrivacyInfo.xcprivacy"),
                .process("Resources/ArticleTemplateBank.json"),
                .process("Resources/Seeds/seed_data.json"),
                .process("Resources/Seeds/roots.json"),
                .process("Resources/Icons/Tab"),
                .process("Resources/Localizable.xcstrings"),
                .process("Resources/Acknowledgements.plist")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "\(packageRootPath)/Sources/Lexical/SupportingFiles/Info.plist"
                ], .when(platforms: [.iOS]))
            ]
        ),
        .executableTarget(
            name: "LexicalWidget",
            dependencies: ["LexicalCore"],
            exclude: [
                "SupportingFiles"
            ],
            resources: [
                .process("Resources/PrivacyInfo.xcprivacy"),
                .process("Resources/Localizable.xcstrings")
            ],
            linkerSettings: [
                .unsafeFlags([
                    "-e", "_NSExtensionMain", // Extension entry point
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", "\(packageRootPath)/Sources/LexicalWidget/SupportingFiles/Info.plist"
                ], .when(platforms: [.iOS]))
            ]
        ),
        .testTarget(
            name: "LexicalCoreTests",
            dependencies: ["LexicalCore"],
            // Read by path (#filePath) so the iOS-hosted test bundle shares it.
            exclude: ["Fixtures/fsrs45_golden_vectors.json"]
        ),
        .testTarget(
            name: "LexicalTests",
            dependencies: ["Lexical", "LexicalCore"]
        )
    ]
)
