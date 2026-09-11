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

/// File-based handoff of review commands from extension processes to the app.
/// Staging writes one atomically replaced JSON file per command ID; claiming
/// atomically moves the file into a processing directory, so a command is
/// consumed exactly once across processes. A failed consumption releases the
/// command back to pending for an idempotent retry.
public struct PendingReviewCommandStore: Sendable {
    private let pendingURL: URL
    private let processingURL: URL

    public init(directoryURL: URL) {
        pendingURL = directoryURL.appendingPathComponent(
            "pending", isDirectory: true
        )
        processingURL = directoryURL.appendingPathComponent(
            "processing", isDirectory: true
        )
    }

    public static func appGroup() -> PendingReviewCommandStore? {
        FileManager.default
            .containerURL(
                forSecurityApplicationGroupIdentifier:
                    Persistence.appGroupIdentifier
            )
            .map { containerURL in
                PendingReviewCommandStore(
                    directoryURL: containerURL.appendingPathComponent(
                        "pending-review-commands", isDirectory: true
                    )
                )
            }
    }

    public func stage(_ command: PendingReviewCommand) throws {
        try ensureDirectories()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        let data = try encoder.encode(command)
        // Data.write(.atomic) replaces via rename, so re-staging the same
        // command ID stays idempotent.
        try data.write(to: fileURL(for: command.id, in: pendingURL), options: .atomic)
    }

    public func claimAll() -> [PendingReviewCommand] {
        try? ensureDirectories()
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: pendingURL,
            includingPropertiesForKeys: nil
        ) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        var claimed: [PendingReviewCommand] = []
        for file in files where file.pathExtension == "json" {
            let destination = processingURL.appendingPathComponent(
                file.lastPathComponent
            )
            do {
                // moveItem is the atomic claim: it fails if another process
                // already claimed this command.
                try FileManager.default.moveItem(at: file, to: destination)
            } catch {
                continue
            }

            if let data = try? Data(contentsOf: destination),
               let command = try? decoder.decode(
                   PendingReviewCommand.self, from: data
               ) {
                claimed.append(command)
            } else {
                // Undecodable file: drop it rather than retrying forever.
                try? FileManager.default.removeItem(at: destination)
            }
        }
        return claimed.sorted { $0.createdAt < $1.createdAt }
    }

    public func complete(_ id: String) {
        try? FileManager.default.removeItem(
            at: fileURL(for: id, in: processingURL)
        )
    }

    public func release(_ id: String) {
        try? FileManager.default.moveItem(
            at: fileURL(for: id, in: processingURL),
            to: fileURL(for: id, in: pendingURL)
        )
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
            try FileManager.default.createDirectory(
                at: url,
                withIntermediateDirectories: true
            )
        }
    }

    private func fileURL(for id: String, in directory: URL) -> URL {
        directory.appendingPathComponent("\(id).json")
    }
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
