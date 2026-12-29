import Foundation
import SwiftData
import Testing
@testable import Sequence93

/// Uses real files in a temporary folder. Nothing here is in iCloud, so files
/// that aren't downloaded can only be tried by hand.
@MainActor
struct SongFolderTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let player: QueuePlayer
    /// Where songs are added from.
    private let source: URL
    private let root: URL
    private let indexURL: URL

    init() throws {
        source = try Fixtures.folder()
        root = try Fixtures.folder()
        indexURL = try Fixtures.folder().appending(path: "index.json")
        container = try Fixtures.container()
        player = try QueuePlayer(container: container, defaults: defaults, folderIndexURL: indexURL, playlistStateURL: indexURL.appendingPathExtension("playlists"))
        player.session.volume = 0
    }

    private func write(_ title: String, as name: String? = nil, in folder: URL? = nil) throws -> URL {
        let url = (folder ?? source).appending(path: name ?? "\(title).mod")
        try Fixtures.mod(title: title).write(to: url)
        return url
    }

    private func hash(_ title: String) -> String {
        ModuleFileContents.hash(Fixtures.mod(title: title))
    }

    private var folderFiles: [String] {
        get throws { try FileManager.default.subpathsOfDirectory(atPath: root.path).filter { $0.hasSuffix(".mod") }.sorted() }
    }

    private var isInFolder: [Bool] {
        player.playlists.queue.files.map { player.library.folder?.hasSong($0.contentHash) == true }
    }

    @Test func addedSongsAreCopiedAndOutliveTheirFiles() async throws {
        await player.useFolder(root)
        let two = try write("two")
        await player.open([try write("one"), two])
        #expect(try folderFiles == ["Songs/one.mod", "Songs/two.mod"])
        #expect(try Data(contentsOf: root.appending(path: "Songs/one.mod")) == Fixtures.mod(title: "one"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Songs").path).count == 2)

        try FileManager.default.removeItem(at: two)
        player.playNext()

        #expect(player.songTitle == "two")
        #expect(player.missingFiles.isEmpty)
    }

    @Test func editsToAPlaylistReachTheFolder() async throws {
        await player.useFolder(root)
        let list = try player.playlists.create(named: "Mine")
        await player.add([try write("one"), try write("two")], to: list)

        let url = root.appending(path: "Playlists/Mine.m3u8")
        for _ in 0..<300 where (try? String(contentsOf: url, encoding: .utf8))?.contains("two.mod") != true {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(try String(contentsOf: url, encoding: .utf8).contains("../Songs/two.mod"))
    }

    @Test func unreadableFilesAreCounted() async throws {
        _ = try write("good", in: root)
        let bad = try write("bad", in: root)
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: bad.path)
        await player.useFolder(root)

        let folder = try #require(player.library.folder)
        #expect(folder.songCount == 1)
        #expect(Array(folder.unreadable.keys) == ["bad.mod"])
    }

    /// Choosing a folder copies in what's in the lists. A song that can't be
    /// found keeps its place, and is copied when it's added again.
    @Test func choosingAFolderCopiesTheListsAndKeepsMissingSongs() async throws {
        let gone = try write("gone")
        await player.open([try write("one"), gone])
        let list = try player.playlists.create(named: "Mine", files: player.playlists.queue.files)
        try FileManager.default.removeItem(at: gone)

        await player.useFolder(root)

        #expect(isInFolder == [true, false])
        #expect(list.files.map(\.moduleTitle) == ["one", "gone"])
        #expect(player.missingFiles == [hash("gone")])
        await player.open([try write("gone")])
        #expect(player.missingFiles.isEmpty)
        #expect(isInFolder == [true, true, true])
        #expect(try folderFiles == ["Songs/gone.mod", "Songs/one.mod"])
    }

    @Test func songsAlreadyInTheFolderAreNotCopiedAgain() async throws {
        let mods = root.appending(path: "Mods", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: mods, withIntermediateDirectories: true)
        _ = try write("one", as: "renamed.mod", in: mods)
        let two = try write("two", in: mods)
        await player.useFolder(root)

        await player.open([try write("one"), two])

        #expect(isInFolder == [true, true])
        #expect(try folderFiles == ["Mods/renamed.mod", "Mods/two.mod"])
    }

    @Test func differentSongsWithTheSameNameBothFit() async throws {
        let other = try Fixtures.folder()
        await player.useFolder(root)
        await player.open([try write("one", as: "song.mod"), try write("two", as: "song.mod", in: other)])

        #expect(try folderFiles == ["Songs/song 2.mod", "Songs/song.mod"])
        #expect(isInFolder == [true, true])
    }

    @Test func songsAreFoundAfterMovingInTheFolder() async throws {
        await player.useFolder(root)
        await player.open([try write("one"), try write("two")])
        try FileManager.default.removeItem(at: source)
        try FileManager.default.moveItem(at: root.appending(path: "Songs/two.mod"), to: root.appending(path: "elsewhere.mod"))

        await player.refreshFolder()
        player.playNext()

        #expect(player.songTitle == "two")
        #expect(player.library.folder?.songCount == 2)
    }

    /// A file that has been changed is a different song, and must not be played
    /// or indexed as the old one.
    @Test func aChangedFileFallsBackToTheOriginal() async throws {
        await player.useFolder(root)
        await player.open([try write("one"), try write("two")])
        _ = try write("different", as: "Songs/two.mod", in: root)

        player.playNext()
        #expect(player.songTitle == "two")

        await player.refreshFolder()
        #expect(player.library.folder?.hasSong(hash("different")) == true)
        #expect(isInFolder == [true, true])
        #expect(try folderFiles.count == 3)
    }

    @Test func aFolderThatGoesAwayLosesNothing() async throws {
        await player.useFolder(root)
        await player.open([try write("one"), try write("two")])
        let away = try Fixtures.folder().appending(path: "away", directoryHint: .isDirectory)
        try FileManager.default.moveItem(at: root, to: away)

        await player.refreshFolder()
        #expect(player.library.folder == nil)
        #expect(player.library.isFolderMissing)
        player.playNext()
        #expect(player.songTitle == "two")
        #expect(player.playlists.queue.entries.count == 2)

        try FileManager.default.moveItem(at: away, to: root)
        await player.refreshFolder()
        #expect(isInFolder == [true, true])
        #expect(!player.library.isFolderMissing)
    }

    /// These are how everyone starts, so there's nothing to report.
    @Test func noFolderAndAnEmptyOneAreNotErrors() async throws {
        await player.refreshFolder()
        #expect(player.error == nil)
        #expect(!player.library.isFolderMissing)

        await player.useFolder(root)
        await player.refreshFolder()

        #expect(player.error == nil)
        #expect(!player.library.isFolderMissing)
    }

    @Test func theFolderAndSettingAreRemembered() async throws {
        await player.useFolder(root)
        await player.open([try write("one")])
        player.isCopyingSongs = false
        await player.open([try write("two")])
        #expect(isInFolder == [true, false])

        let relaunched = try QueuePlayer(container: container, defaults: defaults, folderIndexURL: indexURL, playlistStateURL: indexURL.appendingPathExtension("playlists"))
        #expect(!relaunched.isCopyingSongs)
        relaunched.library.openFolder()
        // From the index, before anything is scanned.
        #expect(relaunched.library.folder?.hasSong(hash("one")) == true)

        relaunched.library.forgetFolder()
        #expect(relaunched.library.folder == nil)
        #expect(try folderFiles == ["Songs/one.mod"])
    }

    /// An index from when songs had SHA-256 hashes looks like this. Using it
    /// would leave every song in the folder unfindable.
    @Test func anIndexWithOldHashesIsIgnored() throws {
        _ = try write("one", in: root)
        let index: [String: Any] = [
            "root": root.path,
            "songs": [["path": "one.mod", "contentHash": String(repeating: "ab", count: 32), "size": 1, "modified": 0]],
        ]
        try JSONSerialization.data(withJSONObject: index).write(to: indexURL)

        #expect(SongFolder(root: root, indexURL: indexURL).songCount == 0)
    }

    /// Clearing must never remove the only file of a song, or files the user
    /// has organized.
    @Test func clearingKeepsTheOnlyFileOfASong() async throws {
        let gone = try write("gone")
        let changed = try write("changed")
        _ = try write("mine", in: root)
        await player.useFolder(root)
        await player.open([try write("one"), gone, changed, try write("mine")])
        try FileManager.default.removeItem(at: gone)
        _ = try write("different", as: "changed.mod")
        #expect(await player.clearCopies() == nil)
        player.isCopyingSongs = false

        #expect(await player.clearCopies() == 2)

        #expect(try folderFiles == ["Songs/changed.mod", "Songs/gone.mod", "mine.mod"])
        #expect(isInFolder == [false, true, true, true])
        for title in ["gone", "changed", "mine"] {
            player.playNext()
            #expect(player.songTitle == title)
        }
    }

    /// Files that aren't on the device can't be read to see what they are, so a
    /// playlist's word is taken for it, even in a later launch. Here a file that
    /// turns up after the folder was scanned stands in for one.
    @Test func aPlaylistSaysWhereAnUnreadSongIs() async throws {
        let playlists = root.appending(path: "Playlists")
        try FileManager.default.createDirectory(at: playlists, withIntermediateDirectories: true)
        let songs = ["one", "two"].map {
            PlaylistFile.Song(key: hash($0), path: "../Songs/\($0).mod", title: $0)
        }
        let file = PlaylistFile(version: PlaylistFile.currentVersion, id: "ABC", name: "Mine", songs: songs)
        try Data(file.text.utf8).write(to: playlists.appending(path: "Mine.m3u8"))
        await player.useFolder(root)
        let copies = root.appending(path: "Songs")
        try FileManager.default.createDirectory(at: copies, withIntermediateDirectories: true)
        _ = try write("one", in: copies)
        // Not what the playlist says it is.
        _ = try write("other", as: "two.mod", in: copies)

        let folder = SongFolder(root: root, indexURL: indexURL)
        #expect(try folder.data(for: hash("one"), downloads: true) == Fixtures.mod(title: "one"))
        #expect(folder.hasSong(hash("one")))
        #expect(try folder.data(for: hash("two"), downloads: true) == nil)

        player.play(try #require(player.playlists.playlists.first))
        #expect(player.songTitle == "one")
    }

    @Test func spaceUsedIsTheSizeOfTheFiles() async throws {
        await player.useFolder(root)
        await player.open([try write("one"), try write("two")])
        #expect(player.library.folder?.size == 2 * Fixtures.mod(title: "one").count)
    }
}
