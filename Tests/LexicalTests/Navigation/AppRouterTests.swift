import Foundation
import UserNotifications
import XCTest
import LexicalCore
@testable import Lexical

@MainActor
final class AppRouterTests: XCTestCase {
    func testMissingArticleShowsRecoverableState() async {
        let model = ArticleDestinationModel(articleStore: ControlledArticleStore())
        await model.load(id: UUID())
        if case .failed(let message) = model.state {
            XCTAssertFalse(message.isEmpty)
        } else { XCTFail("A missing article must not show another article or a generic tab") }
    }

    func testArticleRouteSelectsReadingAndCarriesExactID() throws {
        let id = UUID()
        let route = try AppRoute(url: XCTUnwrap(URL(string: "lexical://article?id=\(id.uuidString)")))
        let router = AppRouter()
        router.selectedTab = 4
        router.navigate(to: route)
        XCTAssertEqual(router.selectedTab, 0)
        XCTAssertEqual(router.presentation, .article(id: id))
        XCTAssertEqual(try JSONDecoder().decode(AppRoute.self, from: JSONEncoder().encode(route)), route)
    }

    func testMalformedArticleLinkShowsRecoveryRatherThanOpeningGenericReading() {
        let router = AppRouter()
        router.selectedTab = 4
        router.handle(url: URL(string: "lexical://article?id=invalid")!)
        XCTAssertNotNil(router.routeError)
        XCTAssertNil(router.presentation)
        XCTAssertEqual(router.selectedTab, 4)
    }

    func testReviewRouteClosesArticleAndStartsReview() {
        let router = AppRouter()
        router.navigate(to: .article(id: UUID()))
        router.navigate(to: .reviewSession)
        XCTAssertEqual(router.selectedTab, 2)
        XCTAssertNil(router.presentation)
        XCTAssertEqual(router.reviewStartSignal, 1)
    }

    func testConsumingPendingRoutesNavigatesToNewestExactlyOnce() throws {
        let store = makeStore()
        let id = UUID()
        try store.stage(.reviewSession, now: Date(timeIntervalSince1970: 1_720_000_000))
        try store.stage(.article(id: id), now: Date(timeIntervalSince1970: 1_720_000_010))
        let router = AppRouter(pendingRoutes: store)

        router.consumePendingRoutes()
        XCTAssertEqual(router.presentation, .article(id: id))
        XCTAssertEqual(router.selectedTab, 0)
        XCTAssertEqual(router.reviewStartSignal, 0, "a superseded route must not fire")

        router.presentation = nil
        router.consumePendingRoutes()
        XCTAssertNil(router.presentation, "a warm resume after relaunch must not replay the route")
        XCTAssertEqual(store.pendingCount(), 0)
    }

    func testLiveDeepLinkDiscardsStaleStagedRoutes() throws {
        let store = makeStore()
        try store.stage(.reviewSession)
        let router = AppRouter(pendingRoutes: store)

        router.handle(url: URL(string: "lexical://reading")!)
        router.consumePendingRoutes()

        XCTAssertEqual(router.selectedTab, 0)
        XCTAssertEqual(router.reviewStartSignal, 0)
        XCTAssertEqual(store.pendingCount(), 0)
    }

#if canImport(UIKit)
    /// Cold-start action taps are delivered to whatever delegate exists when
    /// the process finishes launching; a lazily assigned delegate drops them.
    func testLaunchAssignsNotificationDelegateSynchronouslyAndForwardsTaps() throws {
        let delegate = AppDelegate()
        _ = delegate.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)
        XCTAssertTrue(UNUserNotificationCenter.current().delegate === delegate)

        // The host app's router consumes the staged file immediately, so the
        // observable proof of forwarding is the staging notification itself.
        let staged = expectation(forNotification: PendingRouteStore.stagedNotification, object: nil)
        let completed = expectation(description: "completion handler called")
        delegate.userNotificationCenter(
            UNUserNotificationCenter.current(),
            didReceive: try makeNotificationResponse(
                actionIdentifier: NotificationAction.reviewNow,
                userInfo: ["route": BanditScheduler.routeReviewSession]
            )
        ) { completed.fulfill() }
        wait(for: [staged, completed], timeout: 2)
    }

    private func makeNotificationResponse(actionIdentifier: String, userInfo: [AnyHashable: Any]) throws -> UNNotificationResponse {
        let notificationType = try XCTUnwrap(NSClassFromString("UNNotification") as? NSObject.Type)
        let responseType = try XCTUnwrap(NSClassFromString("UNNotificationResponse") as? NSObject.Type)
        let content = UNMutableNotificationContent()
        content.userInfo = userInfo
        let notification = notificationType.init()
        notification.setValue(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil), forKey: "request")
        let response = responseType.init()
        response.setValue(actionIdentifier, forKey: "actionIdentifier")
        response.setValue(notification, forKey: "notification")
        return try XCTUnwrap(response as? UNNotificationResponse)
    }
#endif

    private func makeStore() -> PendingRouteStore {
        PendingRouteStore(directoryURL: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    }
}
