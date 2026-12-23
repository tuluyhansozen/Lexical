import SwiftData
import Foundation

// Centralized persistence configuration
public struct Persistence {
    public static let appGroupIdentifier = "group.com.lexical.Lexical"

    #if DEBUG
    /// Debug/UI-test hook: forces the failed-store path without touching data.
    public static let simulatedFailureArgument = "-lexical-simulate-storage-failure"
    #endif

    public struct StorageFailure: Sendable, Equatable {
        public let message: String
        public let storeURL: URL?
        public let detail: String

        public init(message: String, storeURL: URL?, detail: String) {
            self.message = message
            self.storeURL = storeURL
            self.detail = detail
        }
    }

    public enum StoreLoadState {
        case ready(ModelContainer)
        case failed(StorageFailure)

        public var failure: StorageFailure? {
            if case .failed(let failure) = self { return failure }
            return nil
        }
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cachedState: StoreLoadState?

    /// The result of loading the persistent store. A failure never falls
    /// through to a writable-looking ephemeral store; the app presents
    /// recovery UI instead.
    public static var storeLoadState: StoreLoadState {
        lock.lock()
        defer { lock.unlock() }
        if let cachedState {
            return cachedState
        }
        let state = attemptLoad()
        cachedState = state
        return state
    }

    /// Re-attempts the load (Retry in recovery UI, or after a user-confirmed
    /// reset).
    @discardableResult
    public static func retryLoad() -> StoreLoadState {
        lock.lock()
        defer { lock.unlock() }
        let state = attemptLoad()
        cachedState = state
        return state
    }

    nonisolated(unsafe) private static var overrideContainer: ModelContainer?

    public static var sharedModelContainer: ModelContainer {
        get {
            lock.lock()
            let override = overrideContainer
            lock.unlock()
            if let override {
                return override
            }
            switch storeLoadState {
            case .ready(let container):
                return container
            case .failed:
                return recoveryPlaceholderContainer
            }
        }
        set {
            // Test seam: suites install their own isolated containers.
            lock.lock()
            overrideContainer = newValue
            lock.unlock()
        }
    }

    /// Resolved on-disk store location (app group preferred).
    public static var storeURL: URL {
        if let sharedURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) {
            return sharedURL.appendingPathComponent("Lexical.sqlite")
        }
        return URL.documentsDirectory.appendingPathComponent("Lexical.sqlite")
    }

    private static func attemptLoad() -> StoreLoadState {
        let schema = Schema(LexicalSchemaV6.models)

        if isRunningTests {
            do {
                let configuration = ModelConfiguration(
                    isStoredInMemoryOnly: true,
                    cloudKitDatabase: .none
                )
                return .ready(
                    try ModelContainer(
                        for: schema,
                        migrationPlan: LexicalMigrationPlan.self,
                        configurations: [configuration]
                    )
                )
            } catch {
                return .failed(
                    StorageFailure(
                        message: "The in-memory test store failed to load.",
                        storeURL: nil,
                        detail: String(describing: error)
                    )
                )
            }
        }

        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains(simulatedFailureArgument) {
            return .failed(
                StorageFailure(
                    message: "Simulated storage failure for UI testing.",
                    storeURL: storeURL,
                    detail: "simulated"
                )
            )
        }
        #endif

        let url = storeURL
        // CloudKit sync is a custom incremental engine, not SwiftData
        // mirroring. With the iCloud entitlement present, the default
        // .automatic would enable mirroring and reject this schema
        // (.unique attributes).
        let configuration = ModelConfiguration(
            url: url,
            allowsSave: true,
            cloudKitDatabase: .none
        )

        do {
            let container = try ModelContainer(
                for: schema,
                migrationPlan: LexicalMigrationPlan.self,
                configurations: [configuration]
            )
            return .ready(container)
        } catch {
            print("⚠️ Persistence: store load failed: \(error)")
            return .failed(
                StorageFailure(
                    message: String(
                        localized: "Lexical could not open your on-device data safely. Your original data was left untouched.",
                        bundle: .lexicalCore
                    ),
                    storeURL: url,
                    detail: String(describing: error)
                )
            )
        }
    }

    /// Read-only in-memory container handed to consumers while the recovery
    /// UI is on screen. Saves fail loudly; nothing here masquerades as the
    /// real store.
    private static let recoveryPlaceholderContainer: ModelContainer = {
        let schema = Schema(LexicalSchemaV6.models)
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: true,
            allowsSave: false,
            cloudKitDatabase: .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Creating an empty in-memory container cannot fail in practice;
            // there is no meaningful degraded mode below this point.
            fatalError("Could not create recovery placeholder container: \(error)")
        }
    }()

    private static var isRunningTests: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["XCTestConfigurationFilePath"] != nil || environment["XCTestBundlePath"] != nil {
            return true
        }

        return ProcessInfo.processInfo.arguments.contains { argument in
            argument.localizedCaseInsensitiveContains("xctest")
        }
    }
}
