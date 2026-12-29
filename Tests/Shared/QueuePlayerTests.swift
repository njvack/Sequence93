import Foundation
import SwiftData
import Testing
@testable import Sequence93

/// These load real (tiny) modules but never check that audio is running,
/// because CI machines may not have an output device.
@MainActor
struct QueuePlayerTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let player: QueuePlayer
    private let folder: URL

    init() throws {
        container = try Fixtures.container()
        player = try QueuePlayer(container: container, defaults: defaults)
        player.session.volume = 0
        folder = try Fixtures.folder()
    }

    private func write(_ data: Data, as name: String) throws -> URL {
        let url = folder.appending(path: name)
        try data.write(to: url)
        return url
    }

    private func writeModule(_ title: String) throws -> URL {
        try write(Fixtures.mod(title: title), as: "\(title).mod")
    }

    private var titles: [String?] {
        player.playlists.queue.entries.map { $0.trackerFile?.moduleTitle }
    }

    @Test func openingAppendsAndLoadsTheFirst() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])
        player.pause()

        #expect(titles == ["one", "two"])
        #expect(player.songTitle == "one")
        #expect(player.order.current?.id == player.playlists.queue.entries.first?.id)
    }

    /// On iOS, the system has to give us its audio first, which takes a while.
    @Test func controlsWorkWhileAudioIsBeingPrepared() async throws {
        let delegate = SlowDelegate()
        player.delegate = delegate
        await player.open([try writeModule("one"), try writeModule("two")])
        #expect(!player.session.isPlaying)

        // It was about to play, so this plays the next one.
        player.playNext()
        #expect(player.songTitle == "two")
        await delegate.waitForPreparations(2)

        player.togglePlayPause()
        delegate.finish()
        try await Task.sleep(for: .milliseconds(100))
        #expect(!player.session.isPlaying)
        #expect(player.error == nil)
    }

    @Test func openingTheSameFileTwiceSharesOneRecord() async throws {
        let url = try writeModule("one")
        await player.open([url])
        await player.open([url])

        #expect(titles == ["one", "one"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFile>()) == 1)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFileLocal>()) == 1)
    }

    @Test func untitledModulesUseTheFileName() async throws {
        await player.open([try write(Fixtures.mod(title: ""), as: "quiet.mod")])
        #expect(player.songTitle == "quiet.mod")
    }

    @Test func foldersAddTheirModulesInNameOrder() async throws {
        _ = try writeModule("song 10")
        _ = try writeModule("song 2")
        _ = try write(Data("hello".utf8), as: "readme.txt")

        await player.open([folder])

        #expect(titles == ["song 2", "song 10"])
        #expect(player.error == nil)
    }

    @Test func aBrokenModuleIsReportedAndTheRestAreAdded() async throws {
        let broken = try write(Data("not a tracker module".utf8), as: "broken.mod")

        await player.open([broken, try writeModule("fine")])

        #expect(titles == ["fine"])
        guard case .loadFailed(let url, _) = player.error else {
            Issue.record("expected .loadFailed, got \(String(describing: player.error))")
            return
        }
        #expect(url.lastPathComponent == "broken.mod")
    }

    @Test func openingOnlyUnsupportedFilesIsAnError() async throws {
        await player.open([try write(Data("hello".utf8), as: "notes.txt")])
        guard case .unsupportedFile = player.error else {
            Issue.record("expected .unsupportedFile, got \(String(describing: player.error))")
            return
        }
        #expect(player.playlists.queue.entries.isEmpty)
    }

    @Test func finishingASongMovesOnAndStopsAfterTheLast() async throws {
        await player.open([try writeModule("one"), try writeModule("two")])

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "two")

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "two")
        #expect(!player.session.isPlaying)
    }

    @Test func missingFilesAreSkippedAndMarked() async throws {
        let gone = try writeModule("gone")
        await player.open([try writeModule("one"), gone, try writeModule("three")])
        try FileManager.default.removeItem(at: gone)

        player.playNext()

        #expect(player.songTitle == "three")
        let file = try #require(player.playlists.queue.entries[1].trackerFile)
        #expect(player.missingFiles == [file.contentHash])
        #expect(player.error == nil)
    }

    @Test func addingToAPlaylistDoesNotStartIt() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one")], to: list)

        #expect(list.files.map(\.moduleTitle) == ["one"])
        #expect(player.session.info == nil)
        #expect(player.playlists.queue.entries.isEmpty)
    }

    @Test func openingGoesToTheQueueAndShowsIt() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.open([try writeModule("one")])

        #expect(titles == ["one"])
        #expect(list.entries.isEmpty)
        #expect(player.playlists.shown === player.playlists.queue)
    }

    @Test func aPlaylistCarriesOnWhileAnotherListIsShown() async throws {
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one"), try writeModule("two")], to: list)
        player.play(list)
        player.playlists.shown = player.playlists.queue

        player.playerSessionDidFinishSong(player.session)

        #expect(player.songTitle == "two")
        #expect(player.order.list === list)
    }

    @Test func deletingThePlayingPlaylistKeepsTheSongButStopsAfterIt() async throws {
        await player.open([try writeModule("queued")])
        let list = try player.playlists.create(named: "Mine")
        await player.add([try writeModule("one"), try writeModule("two")], to: list)
        player.play(list)

        player.playlists.delete(list)
        #expect(player.songTitle == "one")
        #expect(!player.order.hasNext)

        player.playerSessionDidFinishSong(player.session)
        #expect(player.songTitle == "one")
        #expect(!player.session.isPlaying)
    }

    @Test func exportsSongsAndReportsMissingFiles() async throws {
        let gone = try writeModule("gone")
        let one = try writeModule("one")
        await player.open([one, gone])
        try FileManager.default.removeItem(at: gone)
        let url = folder.appending(path: "mine.m3u")

        player.export(player.playlists.queue, to: url)

        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines.first == "#EXTM3U")
        #expect(lines[1] == "#EXTINF:-1,one")
        #expect(lines[2].hasSuffix("/one.mod"))
        guard case .exportIncomplete(let names) = player.error else {
            Issue.record("expected .exportIncomplete, got \(String(describing: player.error))")
            return
        }
        #expect(names == ["gone.mod"])
    }

    @Test func hashIsStable() {
        #expect(ModuleFileContents.hash(Data("abc".utf8))
            == "900150983cd24fb0d6963f7d28e17f72")
    }
}

/// Isn't ready to play until `finish()`.
@MainActor
private final class SlowDelegate: QueuePlayerDelegate {
    private var preparations = 0
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func queuePlayer(_ player: QueuePlayer, didAdd urls: [URL]) {}

    func queuePlayerNeedsPreparation(_ player: QueuePlayer) -> Bool { true }

    func queuePlayerPrepareToPlay(_ player: QueuePlayer) async throws {
        preparations += 1
        await withCheckedContinuation { waiting.append($0) }
    }

    func waitForPreparations(_ count: Int) async {
        while preparations < count {
            await Task.yield()
        }
    }

    func finish() {
        waiting.forEach { $0.resume() }
        waiting = []
    }
}
