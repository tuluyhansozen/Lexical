import Foundation
import SwiftData

/// One widget/extension grading action, transferred to the app process as a
/// file. The `id` doubles as the review event ID, so a retried command can
/// never produce a second FSRS transition.
public struct PendingReviewCommand: Codable, Equatable, Sendable {
    public let id: String
    public let lemma: String
    public let grade: Int
    public let createdAt: Date

    public init(id: String, lemma: String, grade: Int, createdAt: Date) {
        self.id = id
        self.lemma = lemma
        self.grade = grade
        self.createdAt = createdAt
    }
}

/// File-based exactly-once handoff between processes that share a directory.
/// Staging writes one atomically replaced JSON file per ID; claiming
/// atomically moves the file into a processing directory, so an item is
/// consumed exactly once across app and extension processes. A failed
/// consumption releases the item back to pending for an idempotent retry.
public struct PendingFileQueue<Item: Codable & Sendable>: Sendable {
    private let pendingURL: URL
    private let processingURL: URL

    public init(directoryURL: URL) {
        pendingURL = directoryURL.appendingPathComponent("pending", isDirectory: true)
        processingURL = directoryURL.appendingPathComponent("processing", isDirectory: true)
    }

    public func stage(_ item: Item, id: String) throws {
        try ensureDirectories()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(item)
        // Data.write(.atomic) replaces via rename, so re-staging the same ID
        // stays idempotent.
        try data.write(to: fileURL(for: id, in: pendingURL), options: .atomic)
    }

    /// Claims every pending item in file-name order. Callers that need a
    /// stable order sort by a timestamp they stored in the item.
    public func claimAll() -> [Item] {
        try? ensureDirectories()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: pendingURL,
            includingPropertiesForKeys: nil
        ) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        var claimed: [Item] = []
        for file in files where file.pathExtension == "json" {
            let destination = processingURL.appendingPathComponent(file.lastPathComponent)
            do {
                // moveItem is the atomic claim: it fails if another process
                // already claimed this item.
                try FileManager.default.moveItem(at: file, to: destination)
            } catch {
                continue
            }

            if let data = try? Data(contentsOf: destination),
               let item = try? decoder.decode(Item.self, from: data) {
                claimed.append(item)
            } else {
                // Undecodable file: drop it rather than retrying forever.
                try? FileManager.default.removeItem(at: destination)
            }
        }
        return claimed
    }

    public func complete(_ id: String) {
        try? FileManager.default.removeItem(at: fileURL(for: id, in: processingURL))
    }

    public func release(_ id: String) {
        try? FileManager.default.moveItem(
            at: fileURL(for: id, in: processingURL),
            to: fileURL(for: id, in: pendingURL)
        )
    }

    /// Returns items a dead consumer left claimed to pending. Call only when
    /// no consumer can be running, such as at app launch.
    public func requeueInFlight() {
        try? ensureDirectories()
        let files = (try? FileManager.default.contentsOfDirectory(
            at: processingURL,
            includingPropertiesForKeys: nil
        )) ?? []
        for file in files where file.pathExtension == "json" {
            let destination = pendingURL.appendingPathComponent(file.lastPathComponent)
            // A re-staged copy already waiting in pending wins.
            if (try? FileManager.default.moveItem(at: file, to: destination)) == nil {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Drops pending and in-flight items. Used when a live route supersedes
    /// everything staged before it.
    public func discardAll() {
        for url in [pendingURL, processingURL] {
            try? FileManager.default.removeItem(at: url)
        }
    }

    public func pendingCount() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: pendingURL,
            includingPropertiesForKeys: nil
        )) ?? []
        return files.filter { $0.pathExtension == "json" }.count
    }

    private func ensureDirectories() throws {
        for url in [pendingURL, processingURL] {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
    }

    private func fileURL(for id: String, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id).json")
    }
}

/// Review-command handoff from extension processes to the app, backed by
/// `PendingFileQueue` in the app-group container.
public struct PendingReviewCommandStore: Sendable {
    private let queue: PendingFileQueue<PendingReviewCommand>

    public init(directoryURL: URL) {
        queue = PendingFileQueue(directoryURL: directoryURL)
    }

    public static func appGroup() -> PendingReviewCommandStore? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: Persistence.appGroupIdentifier)
            .map { containerURL in
                PendingReviewCommandStore(
                    directoryURL: containerURL.appendingPathComponent("pending-review-commands", isDirectory: true)
                )
            }
    }

    public func stage(_ command: PendingReviewCommand) throws {
        try queue.stage(command, id: command.id)
    }

    public func claimAll() -> [PendingReviewCommand] {
        queue.claimAll().sorted { $0.createdAt < $1.createdAt }
    }

    public func complete(_ id: String) { queue.complete(id) }

    public func release(_ id: String) { queue.release(id) }

    public func requeueInFlight() { queue.requeueInFlight() }

    public func pendingCount() -> Int { queue.pendingCount() }
}

/// App-process consumer: claims staged commands and applies them through
/// `ReviewWriteCoordinator`. A failed save releases the command back to
/// pending so the retry stays idempotent.
@MainActor
public enum PendingReviewCommandConsumer {
    @discardableResult
    public static func consumeAll(
        coordinator: ReviewWriteCoordinator = .shared,
        modelContext: ModelContext,
        store: PendingReviewCommandStore? = .appGroup()
    ) async -> Int {
        guard let store else { return 0 }
        var applied = 0
        for command in store.claimAll() {
            guard (1...4).contains(command.grade), !command.lemma.isEmpty else {
                store.complete(command.id)
                continue
            }
            do {
                // The command ID doubles as the review event ID, so a retry
                // after a crash can never apply a second FSRS transition.
                _ = try await coordinator.recordExplicitReview(
                    eventID: command.id,
                    grade: command.grade,
                    lemma: command.lemma,
                    durationMs: 0
                )
                store.complete(command.id)
                applied += 1
            } catch {
                store.release(command.id)
            }
        }
        if applied > 0 {
            WidgetSnapshotService.refreshSharedSnapshot(modelContext: modelContext)
        }
        return applied
    }
}
