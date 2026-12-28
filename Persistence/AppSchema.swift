import Foundation
import SwiftData

/// The first schema. Its models are copies of how they were, so that stores
/// written with them can still be recognized and migrated. Don't change them.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self]
    }

    @Model
    final class TrackerFile {
        var contentHash: String = ""
        var displayName: String = ""
        var moduleTitle: String?

        init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
            self.contentHash = contentHash
            self.displayName = displayName
            self.moduleTitle = moduleTitle
        }
    }

    @Model
    final class Playlist {
        var name: String?
        @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

        init(name: String? = nil) {
            self.name = name
        }
    }

    @Model
    final class PlaylistEntry {
        var position: Int = 0
        var trackerFile: TrackerFile?
        var playlist: Playlist?

        init(position: Int, trackerFile: TrackerFile? = nil) {
            self.position = position
            self.trackerFile = trackerFile
        }
    }

    @Model
    final class TrackerFileLocal {
        var contentHash: String = ""
        var bookmarkData: Data?
        var lastPlayedOrder: Int = 0
        var lastPlayedRow: Int = 0

        init(contentHash: String, bookmarkData: Data? = nil) {
            self.contentHash = contentHash
            self.bookmarkData = bookmarkData
        }
    }
}

/// Adds loop settings to `TrackerFile`. `TrackerFileLocal` is as it was in
/// version 1. Don't change these models either.
enum SchemaV2: VersionedSchema {
    static let versionIdentifier = Schema.Version(2, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, SchemaV1.TrackerFileLocal.self]
    }

    @Model
    final class TrackerFile {
        var contentHash: String = ""
        var displayName: String = ""
        var moduleTitle: String?
        var loopsForever: Bool?
        var loopRepeats: Int?
        var loopFadeSeconds: Double?

        init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
            self.contentHash = contentHash
            self.displayName = displayName
            self.moduleTitle = moduleTitle
        }
    }

    @Model
    final class Playlist {
        var name: String?
        @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

        init(name: String? = nil) {
            self.name = name
        }
    }

    @Model
    final class PlaylistEntry {
        var position: Int = 0
        var trackerFile: TrackerFile?
        var playlist: Playlist?

        init(position: Int, trackerFile: TrackerFile? = nil) {
            self.position = position
            self.trackerFile = trackerFile
        }
    }
}

/// Adds the last-played subsong to `TrackerFileLocal`. The rest is as it was
/// in version 2.
enum SchemaV3: VersionedSchema {
    static let versionIdentifier = Schema.Version(3, 0, 0)
    static var models: [any PersistentModel.Type] {
        [SchemaV2.TrackerFile.self, SchemaV2.Playlist.self, SchemaV2.PlaylistEntry.self, TrackerFileLocal.self]
    }
}

/// Adds stereo separation to `TrackerFile`. Don't change these models.
enum SchemaV4: VersionedSchema {
    static let versionIdentifier = Schema.Version(4, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self]
    }

    @Model
    final class TrackerFile {
        var contentHash: String = ""
        var displayName: String = ""
        var moduleTitle: String?
        var loopsForever: Bool?
        var loopRepeats: Int?
        var loopFadeSeconds: Double?
        var stereoSeparation: Int?

        init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
            self.contentHash = contentHash
            self.displayName = displayName
            self.moduleTitle = moduleTitle
        }
    }

    @Model
    final class Playlist {
        var name: String?
        @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

        init(name: String? = nil) {
            self.name = name
        }
    }

    @Model
    final class PlaylistEntry {
        var position: Int = 0
        var trackerFile: TrackerFile?
        var playlist: Playlist?

        init(position: Int, trackerFile: TrackerFile? = nil) {
            self.position = position
            self.trackerFile = trackerFile
        }
    }
}

/// Adds loudness and a volume adjustment to `TrackerFile`. Don't change these
/// models.
enum SchemaV5: VersionedSchema {
    static let versionIdentifier = Schema.Version(5, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self]
    }

    @Model
    final class TrackerFile {
        var contentHash: String = ""
        var displayName: String = ""
        var moduleTitle: String?
        var loopsForever: Bool?
        var loopRepeats: Int?
        var loopFadeSeconds: Double?
        var stereoSeparation: Int?
        var volumeOffset: Int?
        var loudnessIntegrated: Double?
        var loudnessPeak: Double?

        init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
            self.contentHash = contentHash
            self.displayName = displayName
            self.moduleTitle = moduleTitle
        }
    }

    @Model
    final class Playlist {
        var name: String?
        @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

        init(name: String? = nil) {
            self.name = name
        }
    }

    @Model
    final class PlaylistEntry {
        var position: Int = 0
        var trackerFile: TrackerFile?
        var playlist: Playlist?

        init(position: Int, trackerFile: TrackerFile? = nil) {
            self.position = position
            self.trackerFile = trackerFile
        }
    }
}

/// Adds an identifier to `Playlist`, and drafts of playlists to the local store.
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)
    static var models: [any PersistentModel.Type] {
        [TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self, PlaylistDraft.self]
    }
}

/// Adds copies of the files themselves to the synced store. The rest is as it
/// was in version 6.
enum SchemaV7: VersionedSchema {
    static let versionIdentifier = Schema.Version(7, 0, 0)
    static var models: [any PersistentModel.Type] {
        SchemaV6.models + [TrackerFileData.self]
    }
}

enum AppMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [
            SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self, SchemaV7.self,
        ]
    }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
            .lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self),
            .lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self),
            .lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self),
            .lightweight(fromVersion: SchemaV6.self, toVersion: SchemaV7.self),
        ]
    }
}

extension ModelContainer {
    static func appContainer() throws -> ModelContainer {
        let syncedConfig = ModelConfiguration(
            "synced",
            schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileData.self]),
            cloudKitDatabase: .none
        )
        let localConfig = ModelConfiguration(
            "local",
            schema: Schema([TrackerFileLocal.self, PlaylistDraft.self]),
            cloudKitDatabase: .none
        )
        return try appContainer(synced: syncedConfig, local: localConfig)
    }

    /// Opens the two stores, migrating them if they're from an older version.
    static func appContainer(synced: ModelConfiguration, local: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(
            for: TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileData.self, TrackerFileLocal.self,
            PlaylistDraft.self,
            migrationPlan: AppMigrationPlan.self,
            configurations: synced, local
        )
    }
}
