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
/// them. Every edit is kept right away and can be undone. For a playlist, edits
/// go in a draft until `save()` makes them part of the playlist itself.
@Observable
final class SongList: Identifiable {
    static let queueID = "queue"

    let id: String
    /// Nil for the queue.
    private(set) var name: String?
    private(set) var entries: [SongEntry] = []
    /// Whether a playlist has changes that haven't been saved.
    private(set) var isEdited = false
    /// Selected rows. Only one list is on screen at a time, so menu commands
    /// can read it here.
    var selection: Set<SongEntry.ID> = []

    @ObservationIgnored weak var delegate: (any SongListDelegate)?
    /// The store this list is in. Set once, by the store.
    @ObservationIgnored weak var store: PlaylistStore?

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "playlists")
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let playlist: Playlist
    /// The playlist's saved songs, in order.
    @ObservationIgnored private var saved: [PlaylistEntry]
    @ObservationIgnored private var draft: PlaylistDraft?

    init(playlist: Playlist, context: ModelContext) throws {
        self.playlist = playlist
        self.context = context
        id = playlist.name == nil ? Self.queueID : playlist.identifier
        name = playlist.name
        saved = playlist.entries.sorted { $0.position < $1.position }

        let identifier = playlist.identifier
        var drafts = FetchDescriptor<PlaylistDraft>(predicate: #Predicate { $0.playlistIdentifier == identifier })
        drafts.fetchLimit = 1
        if name != nil, let draft = try context.fetch(drafts).first {
            self.draft = draft
            isEdited = true
            entries = try Self.files(in: draft, context: context).map(SongEntry.init)
        } else {
            entries = saved.map { SongEntry(trackerFile: $0.trackerFile) }
        }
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

    // MARK: - Saving

    /// Makes the changes part of the playlist. The queue is always saved.
    func save() {
        guard isEdited else {
            return
        }
        writeSaved()
        discardDraft()
        saveContext()
        store?.didSave()
    }

    /// The songs as they were last saved.
    var savedFiles: [TrackerFile] { saved.compactMap(\.trackerFile) }

    /// Changes the saved songs to match a change made on another device. Unsaved
    /// changes here are kept on top of it.
    func replaceSaved(with files: [TrackerFile]) {
        let before = entries
        let filesByHash = Dictionary((files + self.files).map { ($0.contentHash, $0) }, uniquingKeysWith: { first, _ in first })
        var songs = files.map(\.contentHash)
        if isEdited {
            songs = PlaylistMerge(
                base: savedFiles.map(\.contentHash),
                ours: self.files.map(\.contentHash),
                theirs: songs
            ).songs
        }
        // Songs that stay keep their entries, so playback and the selection do too.
        var old = Dictionary(grouping: entries, by: { $0.trackerFile?.contentHash ?? "" })
        let updated = songs.map { hash in
            old[hash]?.isEmpty == false ? old[hash, default: []].removeFirst() : SongEntry(trackerFile: filesByHash[hash])
        }
        entries = files.map(SongEntry.init)
        writeSaved()
        entries = updated
        selection.formIntersection(entries.map(\.id))
        // Undoing past this would undo the other device's change.
        store?.undoManager?.removeAllActions(withTarget: self)
        keepChanges()
        delegate?.songList(self, didChangeFrom: before)
    }

    /// Goes back to the playlist as it was last saved. Can be undone.
    func revertToSaved() {
        guard isEdited else {
            return
        }
        edit(String(localized: "Revert to Saved")) {
            entries = saved.map { SongEntry(trackerFile: $0.trackerFile) }
        }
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
        discardDraft()
        saved = []
        context.delete(playlist)
        saveContext()
    }
}

// MARK: - Private

private extension SongList {
    /// The draft's songs. Records of files are never deleted, so they should
    /// all be there; one that isn't shows up as missing.
    static func files(in draft: PlaylistDraft, context: ModelContext) throws -> [TrackerFile?] {
        let hashes = draft.songs
        let found = try context.fetch(FetchDescriptor<TrackerFile>(predicate: #Predicate { hashes.contains($0.contentHash) }))
        let byHash = Dictionary(found.map { ($0.contentHash, $0) }, uniquingKeysWith: { first, _ in first })
        return hashes.map { byHash[$0] }
    }

    var selectedOffsets: IndexSet {
        IndexSet(entries.indices.filter { selection.contains(entries[$0].id) })
    }

    /// Makes a change, keeps it and registers its undo.
    func edit(_ actionName: String, _ change: () -> Void) {
        let before = entries
        change()
        selection.formIntersection(entries.map(\.id))
        keepChanges()
        store?.undoManager?.registerUndo(withTarget: self) { list in
            list.restore(before, actionName: actionName)
        }
        store?.undoManager?.setActionName(actionName)
        delegate?.songList(self, didChangeFrom: before)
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

    /// Stores the songs: the queue directly, a playlist's in its draft.
    func keepChanges() {
        if isQueue {
            writeSaved()
        } else if entries.elementsEqual(saved, by: { $0.trackerFile === $1.trackerFile }) {
            discardDraft()
        } else {
            let songs = entries.map { $0.trackerFile?.contentHash ?? "" }
            if let draft {
                draft.songs = songs
            } else {
                let draft = PlaylistDraft(playlistIdentifier: id, songs: songs)
                context.insert(draft)
                self.draft = draft
            }
            isEdited = true
        }
        saveContext()
    }

    /// Makes the playlist's saved songs match `entries`, reusing the records
    /// that are there.
    func writeSaved() {
        for (index, entry) in entries.enumerated() {
            guard index < saved.count else {
                let new = PlaylistEntry(position: index, trackerFile: entry.trackerFile)
                context.insert(new)
                new.playlist = playlist
                saved.append(new)
                continue
            }
            if saved[index].position != index {
                saved[index].position = index
            }
            if saved[index].trackerFile !== entry.trackerFile {
                saved[index].trackerFile = entry.trackerFile
            }
        }
        saved.dropFirst(entries.count).forEach(context.delete)
        saved.removeLast(saved.count - entries.count)
    }

    func discardDraft() {
        if let draft {
            context.delete(draft)
        }
        draft = nil
        isEdited = false
    }

    func saveContext() {
        do {
            try context.save()
        } catch {
            Self.logger.error("Couldn't save a playlist: \(error)")
        }
    }
}
