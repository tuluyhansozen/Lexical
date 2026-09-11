import Foundation

/// Durable sync bookkeeping: dirty-entity queues, the server change token,
/// v2 deletion tombstones, v1 migration progress, and the serialized
/// CKSyncEngine state. Persisted as one small JSON file in the app-group
/// container so it survives relaunch.
public final class CloudSyncStateStore: @unchecked Sendable {
    public struct State: Codable, Equatable {
        public var changeToken: String?
        public var dirtyReviewEventIds: Set<String> = []
        public var dirtyWordStateKeys: Set<String> = []
        public var dirtyProfileUserIds: Set<String> = []
        public var tombstonedWordStateKeys: Set<String> = []
        public var pushedTombstoneKeys: Set<String> = []
        public var v1ImportCompleted = false
        public var lastV1SnapshotHash: String?
        public var engineStateData: Data?

        public init() {}
    }

    public static let shared = CloudSyncStateStore(
        fileURL: FileManager.default
            .containerURL(
                forSecurityApplicationGroupIdentifier:
                    Persistence.appGroupIdentifier
            )?
            .appendingPathComponent("cloud-sync-state-v2.json")
    )

    private let lock = NSLock()
    private let fileURL: URL?
    private var state: State

    public init(fileURL: URL?) {
        self.fileURL = fileURL
        if let fileURL,
           let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(State.self, from: data) {
            state = decoded
        } else {
            state = State()
        }
    }

    public var snapshot: State {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    public func mutate(_ change: (inout State) -> Void) {
        lock.lock()
        change(&state)
        let current = state
        lock.unlock()
        persist(current)
    }

    // MARK: - Dirty marking (called from write coordinators)

    public func markReviewEventDirty(id: String, wordStateKey: String) {
        mutate { state in
            state.dirtyReviewEventIds.insert(id)
            state.dirtyWordStateKeys.insert(wordStateKey)
        }
    }

    public func markWordStateDirty(key: String) {
        mutate { $0.dirtyWordStateKeys.insert(key) }
    }

    public func markProfileDirty(userId: String) {
        mutate { $0.dirtyProfileUserIds.insert(userId) }
    }

    public func markWordStateDeleted(key: String) {
        mutate { state in
            state.tombstonedWordStateKeys.insert(key)
            state.dirtyWordStateKeys.remove(key)
        }
    }

    public func markAllDirty(
        reviewEventIds: [String],
        wordStateKeys: [String],
        profileUserIds: [String]
    ) {
        mutate { state in
            state.dirtyReviewEventIds.formUnion(reviewEventIds)
            state.dirtyWordStateKeys.formUnion(wordStateKeys)
            state.dirtyProfileUserIds.formUnion(profileUserIds)
        }
    }

    private func persist(_ state: State) {
        guard let fileURL else { return }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            print("CloudSyncStateStore: persist failed: \(error)")
        }
    }
}
