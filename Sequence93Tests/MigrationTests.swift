import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct MigrationTests {
    /// A library written before loop settings existed has to open with its
    /// queue and bookmarks intact.
    @Test func versionOneLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionOne(synced: syncedURL, local: localURL)

        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext

        let playlist = try #require(try context.fetch(FetchDescriptor<Playlist>()).first)
        let entries = playlist.entries.sorted { $0.position < $1.position }
        #expect(entries.map { $0.trackerFile?.displayName } == ["a.mod", "b.mod"])
        #expect(entries.allSatisfy { $0.trackerFile?.loopSettings == nil })
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))

        let file = try #require(entries.first?.trackerFile)
        file.loopSettings = LoopSettings(repeats: 2)
        try context.save()
        #expect(file.loopSettings?.repeats == 2)
    }

    /// A library written before subsongs could be chosen has to keep its loop
    /// settings, bookmarks and place in the song.
    @Test func versionTwoLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionTwo(synced: syncedURL, local: localURL)

        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext

        let entry = try #require(try context.fetch(FetchDescriptor<PlaylistEntry>()).first)
        #expect(entry.trackerFile?.loopSettings?.repeats == 5)
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))
        #expect(local.lastPlayedOrder == 7)
        #expect(local.lastPlayedSubsong == 0)

        local.lastPlayedSubsong = 2
        try context.save()
        #expect(local.lastPlayedSubsong == 2)
    }

    /// A library written before stereo separation existed has to keep its queue,
    /// loop settings, bookmarks and place in the song.
    @Test func versionThreeLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionThree(synced: syncedURL, local: localURL)

        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext

        let playlist = try #require(try context.fetch(FetchDescriptor<Playlist>()).first)
        let file = try #require(playlist.entries.first?.trackerFile)
        #expect(file.loopSettings == LoopSettings(repeats: 5, fadeSeconds: 3))
        #expect(file.stereoSeparation == nil)
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))
        #expect(local.lastPlayedSubsong == 2)

        file.stereoSeparation = 40
        try context.save()
        #expect(file.stereoSeparation == 40)
    }

    /// A library written before volume adjustment existed has to keep each
    /// song's settings.
    @Test func versionFourLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionFour(synced: syncedURL, local: localURL)

        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext

        let playlist = try #require(try context.fetch(FetchDescriptor<Playlist>()).first)
        let file = try #require(playlist.entries.first?.trackerFile)
        #expect(file.loopSettings == LoopSettings(repeats: 5, fadeSeconds: 3))
        #expect(file.stereoSeparation == 40)
        #expect(file.loudness == nil)
        #expect(file.volumeOffset == nil)
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))
    }

    /// A library written before named playlists existed has to keep its queue
    /// in order, its files' settings and its bookmarks, and take playlists.
    @Test func versionFiveLibrariesStillOpen() throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        try writeVersionFive(synced: syncedURL, local: localURL)

        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext

        let playlists = try PlaylistStore(context: context, defaults: Fixtures.defaults())
        #expect(playlists.playlists.isEmpty)
        #expect(playlists.queue.files.map(\.displayName) == ["a.mod", "b.mod", "a.mod"])
        let file = try #require(playlists.queue.files.first)
        #expect(file.volumeOffset == 3)
        #expect(file.stereoSeparation == 40)
        #expect(file.loudness == Loudness(integrated: -20, peak: -1))
        let local = try #require(try context.fetch(FetchDescriptor<TrackerFileLocal>()).first)
        #expect(local.bookmarkData == Data([1, 2, 3]))

        let list = try playlists.create(named: "Mine", files: [file])
        list.removeAll()
        #expect(try context.fetchCount(FetchDescriptor<PlaylistDraft>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<Playlist>()) == 2)
    }

    /// A library written before it kept copies of files has to keep its queue,
    /// playlists, unsaved changes, settings and bookmarks, even for songs that
    /// can't be found, and take copies.
    @Test func versionSixLibrariesStillOpen() async throws {
        let folder = try Fixtures.folder()
        let syncedURL = folder.appending(path: "synced.store")
        let localURL = folder.appending(path: "local.store")
        let found = folder.appending(path: "found.mod")
        // Big enough to be stored outside the database.
        let sample = [UInt8](repeating: 1, count: 100_000)
        let foundData = Fixtures.mod(title: "found", loopedSample: sample) + Data(count: 1_000_000)
        try foundData.write(to: found)
        try writeVersionSix(synced: syncedURL, local: localURL, found: found)

        do {
            let container = try openCurrent(synced: syncedURL, local: localURL)
            #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFileData>()) == 0)
            let missing = try await TrackLibrary(context: container.mainContext).copyOriginals()
            #expect(missing.map(\.displayName) == ["gone.mod"])
        }
        try FileManager.default.removeItem(at: found)

        // Again, to see what was written.
        let container = try openCurrent(synced: syncedURL, local: localURL)
        let context = container.mainContext
        let playlists = try PlaylistStore(context: context, defaults: Fixtures.defaults())
        #expect(playlists.queue.files.map(\.displayName) == ["found.mod", "gone.mod", "found.mod"])
        let mine = try #require(playlists.playlists.first)
        #expect(mine.name == "Mine")
        #expect(mine.isEdited)
        #expect(mine.files.map(\.displayName) == ["gone.mod"])
        mine.revertToSaved()
        #expect(mine.files.map(\.displayName) == ["gone.mod", "found.mod"])

        let files = playlists.queue.files
        #expect(files[0].volumeOffset == 3)
        #expect(files[1].stereoSeparation == 40)
        let goneLocal = try context.fetch(FetchDescriptor<TrackerFileLocal>()).first { $0.contentHash == "gone" }
        #expect(goneLocal?.bookmarkData == Data([1, 2, 3]))
        #expect(goneLocal?.lastPlayedOrder == 7)
        #expect(try TrackLibrary(context: context).data(for: files[0]) == foundData)
    }

    private func openCurrent(synced syncedURL: URL, local localURL: URL) throws -> ModelContainer {
        try ModelContainer.appContainer(
            synced: ModelConfiguration(
                "synced",
                schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileData.self]),
                url: syncedURL,
                cloudKitDatabase: .none
            ),
            local: ModelConfiguration(
                "local",
                schema: Schema([TrackerFileLocal.self, PlaylistDraft.self]),
                url: localURL,
                cloudKitDatabase: .none
            )
        )
    }

    private func writeVersionSix(synced: URL, local: URL, found: URL) throws {
        let container = try ModelContainer(
            for: TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileLocal.self, PlaylistDraft.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([TrackerFile.self, Playlist.self, PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration(
                "local",
                schema: Schema([TrackerFileLocal.self, PlaylistDraft.self]),
                url: local,
                cloudKitDatabase: .none
            )
        )
        let context = container.mainContext
        let foundHash = ModuleFileContents.hash(try Data(contentsOf: found))
        let foundFile = TrackerFile(contentHash: foundHash, displayName: "found.mod")
        foundFile.volumeOffset = 3
        let goneFile = TrackerFile(contentHash: "gone", displayName: "gone.mod")
        goneFile.stereoSeparation = 40
        context.insert(foundFile)
        context.insert(goneFile)

        let queue = Playlist()
        let mine = Playlist(name: "Mine")
        for (playlist, files) in [(queue, [foundFile, goneFile, foundFile]), (mine, [goneFile, foundFile])] {
            context.insert(playlist)
            for (position, file) in files.enumerated() {
                let entry = PlaylistEntry(position: position, trackerFile: file)
                context.insert(entry)
                entry.playlist = playlist
            }
        }
        context.insert(PlaylistDraft(playlistIdentifier: mine.identifier, songs: ["gone"]))

        context.insert(TrackerFileLocal(contentHash: foundHash, bookmarkData: try ModuleFileContents.bookmark(for: found)))
        let goneLocal = TrackerFileLocal(contentHash: "gone", bookmarkData: Data([1, 2, 3]))
        goneLocal.lastPlayedOrder = 7
        context.insert(goneLocal)
        try context.save()
    }

    private func writeVersionFive(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV5.TrackerFile.self, SchemaV5.Playlist.self, SchemaV5.PlaylistEntry.self, TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV5.TrackerFile.self, SchemaV5.Playlist.self, SchemaV5.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration("local", schema: Schema([TrackerFileLocal.self]), url: local, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let playlist = SchemaV5.Playlist()
        context.insert(playlist)
        let files = ["a.mod", "b.mod"].map { SchemaV5.TrackerFile(contentHash: $0, displayName: $0) }
        files[0].volumeOffset = 3
        files[0].stereoSeparation = 40
        files[0].loudnessIntegrated = -20
        files[0].loudnessPeak = -1
        files.forEach(context.insert)
        for (position, file) in [files[0], files[1], files[0]].enumerated() {
            let entry = SchemaV5.PlaylistEntry(position: position, trackerFile: file)
            context.insert(entry)
            entry.playlist = playlist
        }
        context.insert(TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3])))
        try context.save()
    }

    private func writeVersionFour(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV4.TrackerFile.self, SchemaV4.Playlist.self, SchemaV4.PlaylistEntry.self, TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV4.TrackerFile.self, SchemaV4.Playlist.self, SchemaV4.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration("local", schema: Schema([TrackerFileLocal.self]), url: local, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let playlist = SchemaV4.Playlist()
        context.insert(playlist)
        let file = SchemaV4.TrackerFile(contentHash: "a.mod", displayName: "a.mod")
        file.loopsForever = false
        file.loopRepeats = 5
        file.loopFadeSeconds = 3
        file.stereoSeparation = 40
        context.insert(file)
        let entry = SchemaV4.PlaylistEntry(position: 0, trackerFile: file)
        context.insert(entry)
        entry.playlist = playlist
        context.insert(TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3])))
        try context.save()
    }

    private func writeVersionThree(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV2.TrackerFile.self, SchemaV2.Playlist.self, SchemaV2.PlaylistEntry.self, TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV2.TrackerFile.self, SchemaV2.Playlist.self, SchemaV2.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration("local", schema: Schema([TrackerFileLocal.self]), url: local, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        insertVersionTwoSong(into: context)
        let localFile = TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3]))
        localFile.lastPlayedSubsong = 2
        context.insert(localFile)
        try context.save()
    }

    /// A queue with one song that has its own loop settings. The synced models
    /// didn't change between versions 2 and 3.
    private func insertVersionTwoSong(into context: ModelContext) {
        let playlist = SchemaV2.Playlist()
        context.insert(playlist)
        let file = SchemaV2.TrackerFile(contentHash: "a.mod", displayName: "a.mod")
        file.loopsForever = false
        file.loopRepeats = 5
        file.loopFadeSeconds = 3
        context.insert(file)
        let entry = SchemaV2.PlaylistEntry(position: 0, trackerFile: file)
        context.insert(entry)
        entry.playlist = playlist
    }

    private func writeVersionTwo(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV2.TrackerFile.self, SchemaV2.Playlist.self, SchemaV2.PlaylistEntry.self,
            SchemaV1.TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV2.TrackerFile.self, SchemaV2.Playlist.self, SchemaV2.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration(
                "local",
                schema: Schema([SchemaV1.TrackerFileLocal.self]),
                url: local,
                cloudKitDatabase: .none
            )
        )
        let context = container.mainContext
        insertVersionTwoSong(into: context)
        let localFile = SchemaV1.TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3]))
        localFile.lastPlayedOrder = 7
        context.insert(localFile)
        try context.save()
    }

    private func writeVersionOne(synced: URL, local: URL) throws {
        let container = try ModelContainer(
            for: SchemaV1.TrackerFile.self, SchemaV1.Playlist.self, SchemaV1.PlaylistEntry.self, SchemaV1.TrackerFileLocal.self,
            configurations: ModelConfiguration(
                "synced",
                schema: Schema([SchemaV1.TrackerFile.self, SchemaV1.Playlist.self, SchemaV1.PlaylistEntry.self]),
                url: synced,
                cloudKitDatabase: .none
            ),
            ModelConfiguration("local", schema: Schema([SchemaV1.TrackerFileLocal.self]), url: local, cloudKitDatabase: .none)
        )
        let context = container.mainContext
        let playlist = SchemaV1.Playlist()
        context.insert(playlist)
        for (position, name) in ["a.mod", "b.mod"].enumerated() {
            let file = SchemaV1.TrackerFile(contentHash: name, displayName: name)
            context.insert(file)
            let entry = SchemaV1.PlaylistEntry(position: position, trackerFile: file)
            context.insert(entry)
            entry.playlist = playlist
        }
        context.insert(SchemaV1.TrackerFileLocal(contentHash: "a.mod", bookmarkData: Data([1, 2, 3])))
        try context.save()
    }
}
