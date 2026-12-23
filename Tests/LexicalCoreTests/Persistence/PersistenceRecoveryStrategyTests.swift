import Foundation
import SQLite3
import SwiftData
import XCTest
@testable import LexicalCore

final class PersistenceRecoveryStrategyTests: XCTestCase {
    // MARK: - Reset gating

    private struct BackupRefused: Error {}

    private struct FailingBackupService: StoreBackupServicing {
        let destroyed: SendableBox

        func makeVerifiedBackup(of storeURL: URL) throws -> VerifiedBackup {
            throw BackupRefused()
        }

        func destroyStore(at storeURL: URL) throws {
            destroyed.value = true
        }
    }

    final class SendableBox: @unchecked Sendable {
        var value = false
    }

    func testResetIsBlockedWhenBackupVerificationFails() throws {
        let destroyed = SendableBox()
        let storeURL = temporaryStoreURL()
        try Data("not-a-real-store".utf8).write(to: storeURL)

        XCTAssertThrowsError(
            try StorageRecoveryService.resetLocalData(
                storeURL: storeURL,
                backupService: FailingBackupService(destroyed: destroyed)
            )
        )
        XCTAssertFalse(destroyed.value, "destroy must never run without a verified backup")
        XCTAssertTrue(
            FileManager.default.fileExists(atPath: storeURL.path),
            "store must remain untouched when backup fails"
        )
    }

    func testResetSucceedsAfterVerifiedBackupAndRemovesStore() throws {
        let storeURL = temporaryStoreURL()
        try makeRealSQLiteStore(at: storeURL)

        let backup = try StorageRecoveryService.resetLocalData(storeURL: storeURL)

        XCTAssertFalse(FileManager.default.fileExists(atPath: storeURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: backup.backupURL.path))
        XCTAssertEqual(backup.sourcePageCount, backup.destinationPageCount)
        XCTAssertGreaterThan(backup.destinationPageCount, 0)
    }

    func testBackupOfCorruptStoreFailsVerification() throws {
        let storeURL = temporaryStoreURL()
        try Data("garbage bytes, not sqlite".utf8).write(to: storeURL)

        XCTAssertThrowsError(
            try SQLiteBackupService().makeVerifiedBackup(of: storeURL)
        )
    }

    func testBackupOfMissingStoreThrowsSourceMissing() {
        let storeURL = temporaryStoreURL()
        XCTAssertThrowsError(
            try SQLiteBackupService().makeVerifiedBackup(of: storeURL)
        ) { error in
            guard case SQLiteBackupError.sourceMissing = error as? SQLiteBackupError ?? .backupFailed("") else {
                return XCTFail("expected sourceMissing, got \(error)")
            }
        }
    }

    // MARK: - Load-state semantics

    func testTestProcessLoadsInMemoryReadyState() {
        switch Persistence.storeLoadState {
        case .ready:
            break
        case .failed(let failure):
            XCTFail("test process must get a ready in-memory store: \(failure)")
        }
    }

    func testNoModelUsesExternalStorageSidecars() throws {
        let modelsDirectory = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/LexicalCore/Models")
        let sources = try FileManager.default.contentsOfDirectory(
            at: modelsDirectory,
            includingPropertiesForKeys: nil
        ).filter { $0.pathExtension == "swift" }
        XCTAssertFalse(sources.isEmpty)

        for source in sources {
            let contents = try String(contentsOf: source, encoding: .utf8)
            XCTAssertFalse(
                contents.contains(".externalStorage"),
                "\(source.lastPathComponent) uses .externalStorage; "
                    + "the SQLite online backup alone would then be insufficient for reset safety"
            )
        }
    }

    // MARK: - Helpers

    private func temporaryStoreURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite")
    }

    private func makeRealSQLiteStore(at url: URL) throws {
        var database: OpaquePointer?
        XCTAssertEqual(
            sqlite3_open_v2(
                url.path,
                &database,
                SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE,
                nil
            ),
            SQLITE_OK
        )
        defer { sqlite3_close(database) }
        XCTAssertEqual(
            sqlite3_exec(
                database,
                "CREATE TABLE demo(id INTEGER PRIMARY KEY, name TEXT); INSERT INTO demo(name) VALUES ('lexical');",
                nil,
                nil,
                nil
            ),
            SQLITE_OK
        )
    }
}
