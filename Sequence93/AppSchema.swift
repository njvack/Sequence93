import SwiftData

enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self]
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

extension ModelContainer {
    static func appContainer() throws -> ModelContainer {
        let syncedConfig = ModelConfiguration(
            "synced",
            schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self]),
            cloudKitDatabase: .none
        )
        let localConfig = ModelConfiguration(
            "local",
            schema: Schema([TrackerFileLocal.self]),
            cloudKitDatabase: .none
        )
        return try ModelContainer(
            for: TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self,
            migrationPlan: AppMigrationPlan.self,
            configurations: syncedConfig, localConfig
        )
    }
}
