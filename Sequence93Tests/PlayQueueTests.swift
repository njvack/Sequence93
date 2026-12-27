import Foundation
import SwiftData
import Testing
@testable import Sequence93

@MainActor
struct PlayQueueTests {
    private let container: ModelContainer
    private let defaults = Fixtures.defaults()
    private let queue: PlayQueue

    init() throws {
        container = try Fixtures.container()
        queue = try PlayQueue(context: container.mainContext, defaults: defaults)
    }

    private func files(_ names: String...) -> [TrackerFile] {
        names.map { name in
            let file = TrackerFile(contentHash: name, displayName: name)
            container.mainContext.insert(file)
            return file
        }
    }

    private func names(_ queue: PlayQueue) -> [String] {
        queue.entries.map { $0.trackerFile?.displayName ?? "?" }
    }

    @Test func insertAppendsUnlessGivenAnIndex() {
        queue.insert(files("a", "b"))
        queue.insert(files("c"))
        queue.insert(files("x"), at: 1)
        #expect(names(queue) == ["a", "x", "b", "c"])
    }

    @Test func orderAndCurrentSurviveARelaunch() throws {
        let entries = queue.insert(files("a", "b", "c"))
        queue.setCurrent(entries[1])
        queue.move(fromOffsets: [2], toOffset: 0)

        let reopened = try PlayQueue(context: ModelContext(container), defaults: defaults)

        #expect(names(reopened) == ["c", "a", "b"])
        #expect(reopened.current?.trackerFile?.displayName == "b")
    }

    @Test func idsStayValidAfterInserting() throws {
        let entry = try #require(queue.insert(files("a")).first)
        let id = entry.id
        queue.insert(files("b"))
        #expect(queue.entries.first?.id == id)
    }

    @Test func playsInOrderAndStopsAtTheEnd() {
        let entries = queue.insert(files("a", "b"))
        queue.setCurrent(entries[0])
        #expect(queue.entryAfterCurrent()?.id == entries[1].id)
        queue.setCurrent(entries[1])
        #expect(queue.entryAfterCurrent() == nil)
        #expect(!queue.hasNext)
    }

    @Test func repeatAllWrapsAround() {
        let entries = queue.insert(files("a", "b"))
        queue.repeatMode = .all
        queue.setCurrent(entries[1])
        #expect(queue.entryAfterCurrent()?.id == entries[0].id)
        queue.setCurrent(entries[0])
        #expect(queue.takeEntryBeforeCurrent()?.id == entries[1].id)
    }

    @Test func removingTheCurrentEntryCarriesOnFromWhereItWas() {
        let entries = queue.insert(files("a", "b", "c", "d"))
        queue.setCurrent(entries[1])
        queue.remove([entries[0].id, entries[1].id])
        #expect(queue.current == nil)
        #expect(queue.entryAfterCurrent()?.id == entries[2].id)
    }

    @Test func shufflePlaysEverythingOnce() throws {
        let entries = queue.insert(files("a", "b", "c", "d", "e"))
        queue.isShuffled = true
        queue.setCurrent(entries[2])
        var heard = [entries[2].id]
        while let next = queue.entryAfterCurrent() {
            queue.setCurrent(next)
            heard.append(next.id)
            try #require(heard.count <= entries.count)
        }
        #expect(Set(heard) == Set(entries.map(\.id)))
        #expect(heard.count == entries.count)
    }

    @Test func shuffledPreviousRetracesWhatPlayed() {
        let entries = queue.insert(files("a", "b", "c"))
        queue.isShuffled = true
        queue.setCurrent(entries[2])
        queue.setCurrent(entries[0])
        queue.setCurrent(entries[1])

        for expected in [entries[0], entries[2]] {
            let previous = queue.takeEntryBeforeCurrent()
            #expect(previous?.id == expected.id)
            queue.setCurrent(expected, isGoingBack: true)
        }
        #expect(queue.takeEntryBeforeCurrent() == nil)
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
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        let entries = queue.insert(files("a", "b", "c"))
        queue.undoManager = undoManager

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
}
