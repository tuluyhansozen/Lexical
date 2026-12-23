import Foundation

/// One navigation request staged for the app to consume. The event UUID makes
/// re-staging idempotent and lets a claimed route be completed or released.
public struct PendingRoute: Codable, Equatable, Sendable {
    public let id: UUID
    public let route: AppRoute
    public let createdAt: Date

    public init(id: UUID = UUID(), route: AppRoute, createdAt: Date = Date()) {
        self.id = id
        self.route = route
        self.createdAt = createdAt
    }
}

/// App-group-backed route queue shared by the app, widget, and intents.
/// Every cold, warm, notification, widget, and intent path stages here; only
/// `AppRouter` consumes. Consumption is exactly-once across processes.
public struct PendingRouteStore: Sendable {
    /// Posted in-process after a route is staged so a foregrounded app
    /// consumes it immediately instead of waiting for the next scene change.
    public static let stagedNotification = Notification.Name("LexicalPendingRouteStaged")

    private let queue: PendingFileQueue<PendingRoute>

    public init(directoryURL: URL) {
        queue = PendingFileQueue(directoryURL: directoryURL)
    }

    public static func appGroup() -> PendingRouteStore? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: Persistence.appGroupIdentifier)
            .map { PendingRouteStore(directoryURL: $0.appendingPathComponent("pending-routes", isDirectory: true)) }
    }

    @discardableResult
    public func stage(_ route: AppRoute, now: Date = Date()) throws -> PendingRoute {
        let pending = PendingRoute(route: route, createdAt: now)
        try queue.stage(pending, id: pending.id.uuidString)
        NotificationCenter.default.post(name: Self.stagedNotification, object: nil)
        return pending
    }

    /// Oldest first; the newest is the one the user asked for last.
    public func claimAll() -> [PendingRoute] {
        queue.claimAll().sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
    }

    public func complete(_ id: UUID) { queue.complete(id.uuidString) }

    public func release(_ id: UUID) { queue.release(id.uuidString) }

    public func discardAll() { queue.discardAll() }

    public func pendingCount() -> Int { queue.pendingCount() }
}
