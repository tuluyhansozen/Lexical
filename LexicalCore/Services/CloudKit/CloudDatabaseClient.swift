import Foundation

public struct CloudFetchedChanges: Sendable, Equatable {
    public let changedRecords: [CloudRecord]
    public let deletedRecordNames: [String]
    public let changeToken: String?

    public init(
        changedRecords: [CloudRecord],
        deletedRecordNames: [String],
        changeToken: String?
    ) {
        self.changedRecords = changedRecords
        self.deletedRecordNames = deletedRecordNames
        self.changeToken = changeToken
    }
}

public enum CloudDatabaseError: Error, Equatable {
    case zoneNotFound
    case unavailable(String)
}

/// Transport seam for the incremental sync engine. Production adapters run
/// on CloudKit; tests drive a fake in-memory database so merge and replay
/// logic stays pure and fully unit-tested.
public protocol CloudDatabaseClient: Sendable {
    func ensureZone() async throws
    func modifyRecords(
        saving: [CloudRecord],
        deletingRecordNames: [String]
    ) async throws
    func fetchChanges(since token: String?) async throws -> CloudFetchedChanges
    func fetchRecord(recordName: String) async throws -> CloudRecord?
    /// Creates the record only when absent (optimistic server change tags);
    /// returns false when another device already created it.
    func saveIfAbsent(_ record: CloudRecord) async throws -> Bool
}
