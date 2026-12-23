import Foundation

private final class LexicalCoreBundleToken {}

extension Bundle {
    /// Where LexicalCore's String Catalog lives: the SwiftPM resource bundle
    /// under `swift build`, the framework itself under Xcode.
    public static let lexicalCore: Bundle = {
        #if SWIFT_PACKAGE
        Bundle.module
        #else
        Bundle(for: LexicalCoreBundleToken.self)
        #endif
    }()
}

extension LocalizedStringResource.BundleDescription {
    /// LexicalCore's catalog, for resources such as App Intent dialogs.
    public static var lexicalCore: Self { .atURL(Bundle.lexicalCore.bundleURL) }
}
