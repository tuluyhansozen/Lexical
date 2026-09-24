import Foundation
import SQLite3

public enum SQLiteBackupError: LocalizedError, Equatable {
    case sourceMissing(String)
    case openFailed(String)
    case backupFailed(String)
    case integrityCheckFailed(String)
    case verificationFailed(String)

    public var errorDescription: String? {
        switch self {
        case .sourceMissing(let path):
            return String(localized: "No store exists at \(path).", bundle: .lexicalCore)
        case .openFailed(let message):
            return String(localized: "Could not open database: \(message)", bundle: .lexicalCore)
        case .backupFailed(let message):
            return String(localized: "Backup failed: \(message)", bundle: .lexicalCore)
        case .integrityCheckFailed(let message):
            return String(localized: "Backup verification failed: \(message)", bundle: .lexicalCore)
        case .verificationFailed(let message):
            return String(localized: "Backup verification failed: \(message)", bundle: .lexicalCore)
        }
    }
}

public struct VerifiedBackup: Sendable, Equatable {
    public let backupURL: URL
    public let sourcePageCount: Int
    public let destinationPageCount: Int
}

/// Seam so recovery flows can prove reset is refused when verification fails.
public protocol StoreBackupServicing {
    func makeVerifiedBackup(of storeURL: URL) throws -> VerifiedBackup
    func destroyStore(at storeURL: URL) throws
}

/// Backs up a SwiftData SQLite store with SQLite's online backup API —
/// never by copying the .sqlite/-wal/-shm files independently — and verifies
/// the destination with PRAGMA integrity_check.
public struct SQLiteBackupService: StoreBackupServicing {
    public init() {}

    public func makeVerifiedBackup(of storeURL: URL) throws -> VerifiedBackup {
        guard FileManager.default.fileExists(atPath: storeURL.path) else {
            throw SQLiteBackupError.sourceMissing(storeURL.path)
        }

        let timestamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let backupDirectory = storeURL
            .deletingLastPathComponent()
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent(timestamp, isDirectory: true)
        try FileManager.default.createDirectory(
            at: backupDirectory,
            withIntermediateDirectories: true
        )
        let backupURL = backupDirectory.appendingPathComponent(
            storeURL.lastPathComponent
        )

        var source: OpaquePointer?
        guard sqlite3_open_v2(
            storeURL.path, &source, SQLITE_OPEN_READONLY, nil
        ) == SQLITE_OK else {
            let message = source.map { String(cString: sqlite3_errmsg($0)) }
                ?? "unknown"
            sqlite3_close(source)
            throw SQLiteBackupError.openFailed(message)
        }
        defer { sqlite3_close(source) }

        var destination: OpaquePointer?
        guard sqlite3_open_v2(
            backupURL.path,
            &destination,
            SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
            nil
        ) == SQLITE_OK else {
            let message = destination.map { String(cString: sqlite3_errmsg($0)) }
                ?? "unknown"
            sqlite3_close(destination)
            throw SQLiteBackupError.openFailed(message)
        }
        defer { sqlite3_close(destination) }

        guard let backup = sqlite3_backup_init(
            destination, "main", source, "main"
        ) else {
            throw SQLiteBackupError.backupFailed(
                String(cString: sqlite3_errmsg(destination))
            )
        }

        let stepResult = sqlite3_backup_step(backup, -1)
        let finishResult = sqlite3_backup_finish(backup)
        guard stepResult == SQLITE_DONE, finishResult == SQLITE_OK else {
            throw SQLiteBackupError.backupFailed(
                String(cString: sqlite3_errmsg(destination))
            )
        }

        let integrity = try scalarString(
            destination, query: "PRAGMA integrity_check;"
        )
        guard integrity.lowercased() == "ok" else {
            throw SQLiteBackupError.integrityCheckFailed(integrity)
        }

        let sourcePages = try scalarInt(source, query: "PRAGMA page_count;")
        let destinationPages = try scalarInt(
            destination, query: "PRAGMA page_count;"
        )
        guard destinationPages > 0, destinationPages == sourcePages else {
            throw SQLiteBackupError.verificationFailed(
                "page counts differ: source=\(sourcePages) backup=\(destinationPages)"
            )
        }

        return VerifiedBackup(
            backupURL: backupURL,
            sourcePageCount: sourcePages,
            destinationPageCount: destinationPages
        )
    }

    /// Removes the store and its WAL/SHM sidecars. Only recovery flows that
    /// already hold a verified backup may call this.
    public func destroyStore(at storeURL: URL) throws {
        let fileManager = FileManager.default
        let paths = [
            storeURL,
            URL(fileURLWithPath: storeURL.path + "-wal"),
            URL(fileURLWithPath: storeURL.path + "-shm")
        ]
        for url in paths where fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
    }

    private func scalarString(
        _ database: OpaquePointer?,
        query: String
    ) throws -> String {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW,
              let text = sqlite3_column_text(statement, 0) else {
            sqlite3_finalize(statement)
            throw SQLiteBackupError.verificationFailed("query failed: \(query)")
        }
        let value = String(cString: text)
        sqlite3_finalize(statement)
        return value
    }

    private func scalarInt(
        _ database: OpaquePointer?,
        query: String
    ) throws -> Int {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, query, -1, &statement, nil) == SQLITE_OK,
              sqlite3_step(statement) == SQLITE_ROW else {
            sqlite3_finalize(statement)
            throw SQLiteBackupError.verificationFailed("query failed: \(query)")
        }
        let value = Int(sqlite3_column_int64(statement, 0))
        sqlite3_finalize(statement)
        return value
    }
}

/// User-initiated reset: allowed only after a verified backup succeeds.
public enum StorageRecoveryService {
    @discardableResult
    public static func resetLocalData(
        storeURL: URL,
        backupService: any StoreBackupServicing = SQLiteBackupService()
    ) throws -> VerifiedBackup {
        // A failed or unverified backup must block the reset entirely.
        let backup = try backupService.makeVerifiedBackup(of: storeURL)
        try backupService.destroyStore(at: storeURL)
        return backup
    }
}
