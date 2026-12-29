import Foundation
import Observation
import OSLog
import SwiftData
import SwiftUI

/// Told when a list's songs change, so that playback can keep its place.
protocol SongListDelegate: AnyObject {
    func songList(_ list: SongList, didChangeFrom oldEntries: [SongEntry])
}

/// One song in a list. The same file can be in a list more than once.
struct SongEntry: Identifiable {
    let id = UUID()
    let trackerFile: TrackerFile?
}

/// The songs in the queue or in one playlist, and the edits you can make to
/// them. Every edit is saved right away and can be undone.
@Observable
final class SongList: Identifiable {
    static let queueID = "queue"

    let id: String
    /// Nil for the queue.
    private(set) var name: String?
    private(set) var entries: [SongEntry] = []
    /// Selected rows. Only one list is on screen at a time, so menu commands
    /// can read it here.
    var selection: Set<SongEntry.ID> = []

    @ObservationIgnored weak var delegate: (any SongListDelegate)?
    /// The store this list is in. Set once, by the store.
    @ObservationIgnored weak var store: PlaylistStore?

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "playlists")
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let playlist: Playlist
    /// The stored record of each of `entries`, in order.
    @ObservationIgnored private var records: [PlaylistEntry]

    init(playlist: Playlist, context: ModelContext) {
        self.playlist = playlist
        self.context = context
        id = playlist.name == nil ? Self.queueID : playlist.identifier
        name = playlist.name
        records = playlist.entries.sorted { $0.position < $1.position }
        entries = records.map { SongEntry(trackerFile: $0.trackerFile) }
    }

    var isQueue: Bool { name == nil }

    var title: String { name ?? String(localized: "Queue") }

    var files: [TrackerFile] { entries.compactMap(\.trackerFile) }

    // MARK: - Editing

    /// Inserts `files` at `index`, or at the end. Returns the new entries.
    @discardableResult
    func insert(_ files: [TrackerFile], at index: Int? = nil) -> [SongEntry] {
        guard !files.isEmpty else {
            return []
        }
        let new = files.map(SongEntry.init)
        edit(String(localized: "Add Songs")) {
            entries.insert(contentsOf: new, at: min(index ?? entries.count, entries.count))
        }
        return new
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        edit(String(localized: "Move")) {
            entries.move(fromOffsets: source, toOffset: destination)
        }
    }

    func remove(_ ids: Set<SongEntry.ID>) {
        guard entries.contains(where: { ids.contains($0.id) }) else {
            return
        }
        edit(String(localized: "Remove Songs")) {
            entries.removeAll { ids.contains($0.id) }
        }
    }

    func removeAll() {
        guard !entries.isEmpty else {
            return
        }
        edit(String(localized: "Remove All Songs")) {
            entries = []
        }
    }

    // MARK: - Moving the selection

    var canMoveSelectionUp: Bool {
        !selection.isEmpty && entries.first.map { !selection.contains($0.id) } == true
    }

    var canMoveSelectionDown: Bool {
        !selection.isEmpty && entries.last.map { !selection.contains($0.id) } == true
    }

    /// Moves the selected rows up one, gathering them together if they were
    /// apart.
    func moveSelectionUp() {
        let selected = selectedOffsets
        guard canMoveSelectionUp, let first = selected.first else {
            return
        }
        move(fromOffsets: selected, toOffset: first - 1)
    }

    /// Moves the selected rows down one, gathering them together if they were
    /// apart.
    func moveSelectionDown() {
        let selected = selectedOffsets
        guard canMoveSelectionDown, let last = selected.last else {
            return
        }
        move(fromOffsets: selected, toOffset: last + 2)
    }

    // MARK: - Changing the playlist

    /// Matches a change made on another device.
    func replaceSongs(with files: [TrackerFile]) {
        let before = entries
        // Songs that stay keep their entries, so playback and the selection do too.
        var old = Dictionary(grouping: entries, by: { $0.trackerFile?.contentHash ?? "" })
        entries = files.map { file in
            let hash = file.contentHash
            return old[hash]?.isEmpty == false ? old[hash, default: []].removeFirst() : SongEntry(trackerFile: file)
        }
        selection.formIntersection(entries.map(\.id))
        // Undoing past this would undo the other device's change.
        store?.undoManager?.removeAllActions(withTarget: self)
        writeRecords()
        delegate?.songList(self, didChangeFrom: before)
    }

    /// Call through `PlaylistStore`, which keeps the playlists sorted.
    func setName(_ name: String) {
        playlist.name = name
        self.name = name
        saveContext()
    }

    /// Deletes the playlist from the library and empties the list. If it's
    /// playing, that song carries on, but nothing follows it. Call through
    /// `PlaylistStore`.
    func delete() {
        entries = []
        selection = []
        records = []
        context.delete(playlist)
        saveContext()
    }
}

// MARK: - Private

private extension SongList {
    var selectedOffsets: IndexSet {
        IndexSet(entries.indices.filter { selection.contains(entries[$0].id) })
    }

    /// Makes a change, keeps it and registers its undo.
    func edit(_ actionName: String, _ change: () -> Void) {
        let before = entries
        change()
        selection.formIntersection(entries.map(\.id))
        writeRecords()
        store?.undoManager?.registerUndo(withTarget: self) { list in
            list.restore(before, actionName: actionName)
        }
        store?.undoManager?.setActionName(actionName)
        delegate?.songList(self, didChangeFrom: before)
        if !isQueue {
            store?.didChange()
        }
    }

    /// Puts the songs back as they were. Goes through `edit`, so it can be
    /// redone.
    func restore(_ old: [SongEntry], actionName: String) {
        // The edit may have been made before switching to another list.
        store?.shown = self
        edit(actionName) {
            entries = old
        }
    }

    /// Stores `entries`, reusing the records that are there.
    func writeRecords() {
        for (index, entry) in entries.enumerated() {
            guard index < records.count else {
                let new = PlaylistEntry(position: index, trackerFile: entry.trackerFile)
                context.insert(new)
                new.playlist = playlist
                records.append(new)
                continue
            }
            if records[index].position != index {
                records[index].position = index
            }
            if records[index].trackerFile !== entry.trackerFile {
                records[index].trackerFile = entry.trackerFile
            }
        }
        records.dropFirst(entries.count).forEach(context.delete)
        records.removeLast(records.count - entries.count)
        saveContext()
    }

    func saveContext() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Couldn't save a playlist: \(error)")
        }
    }
}
