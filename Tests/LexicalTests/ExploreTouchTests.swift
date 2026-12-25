import LexicalCore
import SwiftUI
import Testing
@testable import Lexical

@MainActor
struct ExploreTouchTests {
    /// Otherwise a quick tap on a bubble shows nothing until the finger has lifted.
    @Test func bubblesReactAsSoonAsTheyAreTouched() async throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = try WordCatalog.builtIn()
        let store = try LearningStore(
            catalog: catalog,
            container: Storage.open(at: folder.appending(path: "Learning.store"))
        )
        let family = try #require(catalog.families.first)
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: FamilyView(family: family).environment(store))
        window.isHidden = false
        window.layoutIfNeeded()

        let scrollView = try #require(firstScrollView(in: window))
        #expect(!scrollView.delaysContentTouches)
    }

    private func firstScrollView(in view: UIView) -> UIScrollView? {
        view as? UIScrollView ?? view.subviews.lazy.compactMap { firstScrollView(in: $0) }.first
    }
}
