import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct SongListTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let playlists: PlaylistStore
    private let queue: SongList

    init() throws {
        container = try Fixtures.container()
        playlists = try PlaylistStore(context: container.mainContext, defaults: defaults)
        queue = playlists.queue
    }

    private func files(_ names: String...) -> [TrackerFile] {
        names.map { name in
            let file = TrackerFile(contentHash: name, displayName: name)
            container.mainContext.insert(file)
            return file
        }
    }

    private func names(_ list: SongList) -> [String] {
        list.entries.map { $0.trackerFile?.displayName ?? "?" }
    }

    /// The playlists as they'd be after quitting and opening the app again.
    private func relaunch() throws -> PlaylistStore {
        try PlaylistStore(context: ModelContext(container), defaults: defaults)
    }

    /// An undo manager for the lists, with grouping left to the test.
    private func makeUndoManager() -> UndoManager {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        playlists.undoManager = undoManager
        return undoManager
    }

    @Test func insertAppendsUnlessGivenAnIndex() {
        queue.insert(files("a", "b"))
        queue.insert(files("c"))
        queue.insert(files("x"), at: 1)
        #expect(names(queue) == ["a", "x", "b", "c"])
    }

    @Test func movesASelectionAndStopsAtTheEdges() {
        let entries = queue.insert(files("a", "b", "c", "d"))
        queue.selection = [entries[1].id, entries[2].id]
        queue.moveSelectionDown()
        #expect(names(queue) == ["a", "d", "b", "c"])
        #expect(!queue.canMoveSelectionDown)
        queue.moveSelectionUp()
        queue.moveSelectionUp()
        #expect(names(queue) == ["b", "c", "a", "d"])
        #expect(!queue.canMoveSelectionUp)
    }

    @Test func removingAndMovingCanBeUndoneAndRedone() {
        let entries = queue.insert(files("a", "b", "c"))
        let undoManager = makeUndoManager()

        undoManager.beginUndoGrouping()
        queue.move(fromOffsets: [2], toOffset: 0)
        undoManager.endUndoGrouping()
        undoManager.beginUndoGrouping()
        queue.remove([entries[0].id])
        undoManager.endUndoGrouping()
        #expect(names(queue) == ["c", "b"])

        undoManager.undo()
        #expect(names(queue) == ["c", "a", "b"])
        undoManager.undo()
        #expect(names(queue) == ["a", "b", "c"])
        undoManager.redo()
        #expect(names(queue) == ["c", "a", "b"])
    }

    // MARK: - Playlists

    @Test func editsToAPlaylistAreKeptWithoutSaving() throws {
        let list = try playlists.create(named: "Mine", files: files("a", "b", "a"))
        #expect(!list.isEdited)
        list.move(fromOffsets: [1], toOffset: 0)
        list.insert(files("c"))
        #expect(list.isEdited)

        let reopened = try relaunch()
        #expect(reopened.shown.name == "Mine")
        #expect(reopened.shown.isEdited)
        #expect(names(reopened.shown) == ["b", "a", "a", "c"])

        reopened.shown.revertToSaved()
        #expect(names(reopened.shown) == ["a", "b", "a"])
        #expect(!reopened.shown.isEdited)
    }

    @Test func savingMakesEditsPartOfThePlaylist() throws {
        let list = try playlists.create(named: "Mine", files: files("a", "b", "c"))
        list.remove([list.entries[0].id])
        list.save()
        #expect(!list.isEdited)

        let reopened = try relaunch()
        #expect(!reopened.shown.isEdited)
        #expect(names(reopened.shown) == ["b", "c"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaylistDraft>()) == 0)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaylistEntry>()) == 2)
    }

    @Test func undoingBackToTheSavedSongsIsNotAnEdit() throws {
        let list = try playlists.create(named: "Mine", files: files("a", "b"))
        let undoManager = makeUndoManager()
        undoManager.beginUndoGrouping()
        list.removeAll()
        undoManager.endUndoGrouping()
        #expect(list.isEdited)

        playlists.shown = queue
        undoManager.undo()
        #expect(names(list) == ["a", "b"])
        #expect(!list.isEdited)
        // Undo changes something you can see.
        #expect(playlists.shown === list)
    }

    @Test func playlistsStaySortedByName() throws {
        try playlists.create(named: "List 10")
        let second = try playlists.create(named: "List 2")
        #expect(playlists.playlists.map(\.title) == ["List 2", "List 10"])
        playlists.rename(second, to: "Zebra")
        #expect(try relaunch().playlists.map(\.title) == ["List 10", "Zebra"])
    }

    @Test func deletingAPlaylistLeavesTheRestAlone() throws {
        let shared = files("a")
        queue.insert(shared)
        let kept = try playlists.create(named: "Kept", files: shared)
        let doomed = try playlists.create(named: "Doomed", files: shared)
        doomed.removeAll()
        playlists.delete(doomed)

        #expect(playlists.shown === queue)
        #expect(names(kept) == ["a"])
        let reopened = try relaunch()
        #expect(reopened.playlists.map(\.title) == ["Kept"])
        #expect(names(reopened.queue) == ["a"])
        #expect(try container.mainContext.fetchCount(FetchDescriptor<TrackerFile>()) == 1)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<PlaylistDraft>()) == 0)
    }

    @Test func m3uKeepsEachSongOnItsOwnLines() {
        let text = M3UPlaylist.text(for: [
            M3UPlaylist.Song(title: "two\nlines", url: URL(filePath: "/Music/a b.mod")),
        ])
        #expect(text == "#EXTM3U\n#EXTINF:-1,two lines\n/Music/a b.mod\n")
    }
}
