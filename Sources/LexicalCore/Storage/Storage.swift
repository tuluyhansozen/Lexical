import Foundation
import SwiftData

/// Opens the file that holds the learner's progress.
public enum Storage {
    /// Inside Application Support, which is part of the iPhone's own backup.
    public static var defaultURL: URL {
        .applicationSupportDirectory.appending(path: "Learning.store")
    }

    public static func open(at url: URL) throws -> ModelContainer {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let schema = Schema(versionedSchema: SchemaV1.self)
        return try ModelContainer(
            for: schema,
            migrationPlan: MigrationPlan.self,
            configurations: ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        )
    }
}
