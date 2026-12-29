import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct PlayOrderTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let playlists: PlaylistStore
    private let queue: SongList
    private let order: PlayOrder

    init() throws {
        container = try Fixtures.container()
        playlists = try PlaylistStore(context: container.mainContext, defaults: defaults)
        queue = playlists.queue
        order = PlayOrder(playlists: playlists, defaults: defaults)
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

    @Test func orderAndCurrentSurviveARelaunch() throws {
        let entries = queue.insert(files("a", "b", "c"))
        order.setCurrent(entries[1], in: queue)
        queue.move(fromOffsets: [2], toOffset: 0)

        let reopenedLists = try PlaylistStore(context: ModelContext(container), defaults: defaults)
        let reopened = PlayOrder(playlists: reopenedLists, defaults: defaults)

        #expect(names(reopenedLists.queue) == ["c", "a", "b"])
        #expect(reopened.current?.trackerFile?.displayName == "b")
    }

    @Test func thePlayingPlaylistSurvivesARelaunch() throws {
        queue.insert(files("a", "b"))
        let list = try playlists.create(named: "Mine", files: files("c", "d"))
        order.setCurrent(list.entries[1], in: list)

        let reopenedLists = try PlaylistStore(context: ModelContext(container), defaults: defaults)
        let reopened = PlayOrder(playlists: reopenedLists, defaults: defaults)

        #expect(reopened.list.name == "Mine")
        #expect(reopened.current?.trackerFile?.displayName == "d")
    }

    @Test func aDeletedPlaylistLeavesNothingCurrentAfterARelaunch() throws {
        queue.insert(files("a"))
        let list = try playlists.create(named: "Mine", files: files("b"))
        order.setCurrent(list.entries[0], in: list)
        playlists.delete(list)

        let reopenedLists = try PlaylistStore(context: ModelContext(container), defaults: defaults)
        let reopened = PlayOrder(playlists: reopenedLists, defaults: defaults)

        #expect(reopened.list === reopenedLists.queue)
        #expect(reopened.current == nil)
    }

    @Test func switchingListsStartsANewPass() throws {
        let entries = queue.insert(files("a", "b"))
        order.setCurrent(entries[0], in: queue)
        let list = try playlists.create(named: "Mine", files: files("c"))
        order.setCurrent(list.entries[0], in: list)
        #expect(order.played == [list.entries[0].id])

        // The queue isn't playing any more, so editing it changes nothing.
        queue.removeAll()
        #expect(order.current?.id == list.entries[0].id)
    }

    @Test func playsInOrderAndStopsAtTheEnd() {
        let entries = queue.insert(files("a", "b"))
        order.setCurrent(entries[0], in: queue)
        #expect(order.entryAfterCurrent()?.id == entries[1].id)
        order.setCurrent(entries[1], in: queue)
        #expect(order.entryAfterCurrent() == nil)
        #expect(!order.hasNext)
    }

    @Test func repeatAllWrapsAround() {
        let entries = queue.insert(files("a", "b"))
        order.repeatMode = .all
        order.setCurrent(entries[1], in: queue)
        #expect(order.entryAfterCurrent()?.id == entries[0].id)
        order.setCurrent(entries[0], in: queue)
        #expect(order.takeEntryBeforeCurrent()?.id == entries[1].id)
    }

    @Test func removingTheCurrentEntryCarriesOnFromWhereItWas() {
        let entries = queue.insert(files("a", "b", "c", "d"))
        order.setCurrent(entries[1], in: queue)
        queue.remove([entries[0].id, entries[1].id])
        #expect(order.current == nil)
        #expect(order.entryAfterCurrent()?.id == entries[2].id)
    }

    @Test func shufflePlaysEverythingOnce() throws {
        let entries = queue.insert(files("a", "b", "c", "d", "e"))
        order.isShuffled = true
        order.setCurrent(entries[2], in: queue)
        var heard = [entries[2].id]
        while let next = order.entryAfterCurrent() {
            order.setCurrent(next, in: queue)
            heard.append(next.id)
            try #require(heard.count <= entries.count)
        }
        #expect(Set(heard) == Set(entries.map(\.id)))
        #expect(heard.count == entries.count)
    }

    @Test func shuffledPreviousRetracesWhatPlayed() {
        let entries = queue.insert(files("a", "b", "c"))
        order.isShuffled = true
        order.setCurrent(entries[2], in: queue)
        order.setCurrent(entries[0], in: queue)
        order.setCurrent(entries[1], in: queue)

        for expected in [entries[0], entries[2]] {
            let previous = order.takeEntryBeforeCurrent()
            #expect(previous?.id == expected.id)
            order.setCurrent(expected, in: queue, isGoingBack: true)
        }
        #expect(order.takeEntryBeforeCurrent() == nil)
    }
}
