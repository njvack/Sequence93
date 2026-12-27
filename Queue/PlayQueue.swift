import Foundation
import Observation
import OSLog
import SwiftData
import SwiftUI

/// The one persistent, unnamed queue: what's in it, what's current, and what
/// comes next. Every edit is saved right away and can be undone.
@Observable
final class PlayQueue {
    private(set) var entries: [PlaylistEntry] = []
    /// The entry that is loaded in the player.
    private(set) var current: PlaylistEntry?
    /// Entries played in this pass through the queue.
    private(set) var played: Set<PlaylistEntry.ID> = []
    /// Selected rows. There is one window and one queue, so menu commands can
    /// read it here.
    var selection: Set<PlaylistEntry.ID> = []

    var repeatMode: RepeatMode {
        didSet { defaults.set(repeatMode.rawValue, forKey: DefaultsKey.repeatMode) }
    }

    var isShuffled: Bool {
        didSet { defaults.set(isShuffled, forKey: DefaultsKey.isShuffled) }
    }

    /// The window's undo manager.
    @ObservationIgnored weak var undoManager: UndoManager?

    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "queue")
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let playlist: Playlist
    /// When the current entry is removed it keeps playing. This is where it
    /// was, so "next" carries on from there.
    private var removedCurrentIndex: Int?
    /// Entries played while shuffled, oldest first, for "previous".
    private var history: [PlaylistEntry.ID] = []

    init(context: ModelContext, defaults: UserDefaults = .standard) throws {
        self.context = context
        self.defaults = defaults
        repeatMode = defaults.string(forKey: DefaultsKey.repeatMode).flatMap(RepeatMode.init) ?? .off
        isShuffled = defaults.bool(forKey: DefaultsKey.isShuffled)

        let unnamed = FetchDescriptor<Playlist>(predicate: #Predicate { $0.name == nil })
        if let existing = try context.fetch(unnamed).first {
            playlist = existing
        } else {
            playlist = Playlist()
            context.insert(playlist)
            try context.save()
        }
        entries = playlist.entries.sorted { $0.position < $1.position }
        if let index = defaults.object(forKey: DefaultsKey.currentIndex) as? Int, entries.indices.contains(index) {
            current = entries[index]
        }
    }

    // MARK: - Editing

    /// Inserts `files` at `index`, or at the end. Returns the new entries.
    @discardableResult
    func insert(_ files: [TrackerFile], at index: Int? = nil) -> [PlaylistEntry] {
        guard !files.isEmpty else {
            return []
        }
        let index = min(index ?? entries.count, entries.count)
        return edit(String(localized: "Add to Queue")) {
            let new = files.map(makeEntry)
            entries.insert(contentsOf: new, at: index)
            return new
        }
    }

    func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        edit(String(localized: "Move")) {
            entries.move(fromOffsets: source, toOffset: destination)
        }
    }

    func remove(_ ids: Set<PlaylistEntry.ID>) {
        guard entries.contains(where: { ids.contains($0.id) }) else {
            return
        }
        edit(String(localized: "Remove from Queue")) {
            delete(ids)
        }
    }

    func removeAll() {
        guard !entries.isEmpty else {
            return
        }
        edit(String(localized: "Clear Queue")) {
            delete(Set(entries.map(\.id)))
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

    // MARK: - Playing order

    /// Makes `entry` the current one and marks it played. Pass `isGoingBack`
    /// for an entry from `takeEntryBeforeCurrent()`, so that going back twice
    /// doesn't return to where you started.
    func setCurrent(_ entry: PlaylistEntry, isGoingBack: Bool = false) {
        if let current, current.id != entry.id, !isGoingBack {
            history.append(current.id)
        }
        current = entry
        removedCurrentIndex = nil
        played.insert(entry.id)
        saveCurrentIndex()
    }

    /// What plays after the current entry, or nil at the end of the queue.
    /// Shuffled, this is a random pick, so ask once per change of song.
    func entryAfterCurrent() -> PlaylistEntry? {
        if isShuffled {
            let others = entries.filter { $0.id != current?.id }
            if let unplayed = others.filter({ !played.contains($0.id) }).randomElement() {
                return unplayed
            }
            guard repeatMode == .all else {
                return nil
            }
            return others.randomElement() ?? entries.first
        }
        if entries.indices.contains(nextIndex) {
            return entries[nextIndex]
        }
        return repeatMode == .all ? entries.first : nil
    }

    var hasNext: Bool {
        if repeatMode == .all {
            return !entries.isEmpty
        }
        if isShuffled {
            return entries.contains { $0.id != current?.id && !played.contains($0.id) }
        }
        return entries.indices.contains(nextIndex)
    }

    /// Whether every entry has been played, so the next song starts a new pass.
    var isPassComplete: Bool {
        isShuffled
            ? entries.allSatisfy { played.contains($0.id) || $0.id == current?.id }
            : !entries.indices.contains(nextIndex)
    }

    /// Forgets what has been played, to start a new pass.
    func startNewPass() {
        played = []
        history = []
    }

    /// What played before the current entry, or nil if there's nothing to go
    /// back to. Shuffled, this goes back through what was actually played.
    func takeEntryBeforeCurrent() -> PlaylistEntry? {
        if isShuffled {
            while let id = history.popLast() {
                if let entry = entries.first(where: { $0.id == id }) {
                    return entry
                }
            }
            return nil
        }
        let index = (currentIndex ?? removedCurrentIndex ?? 0) - 1
        if entries.indices.contains(index) {
            return entries[index]
        }
        return repeatMode == .all ? entries.last : nil
    }
}

// MARK: - Private

private extension PlayQueue {
    enum DefaultsKey {
        static let repeatMode = "repeatMode"
        static let isShuffled = "isShuffled"
        static let currentIndex = "currentQueueIndex"
    }

    /// An entry as it was before an edit. Deleted entries can't be reused, so
    /// undo makes a new entry for the same file.
    struct Memento {
        let id: PlaylistEntry.ID
        let file: TrackerFile?
    }

    var currentIndex: Int? {
        guard let current else {
            return nil
        }
        return entries.firstIndex { $0.id == current.id }
    }

    var nextIndex: Int {
        currentIndex.map { $0 + 1 } ?? removedCurrentIndex ?? 0
    }

    var selectedOffsets: IndexSet {
        IndexSet(entries.indices.filter { selection.contains(entries[$0].id) })
    }

    func makeEntry(for file: TrackerFile?) -> PlaylistEntry {
        let entry = PlaylistEntry(position: 0, trackerFile: file)
        context.insert(entry)
        entry.playlist = playlist
        return entry
    }

    func delete(_ ids: Set<PlaylistEntry.ID>) {
        if let index = currentIndex, ids.contains(entries[index].id) {
            removedCurrentIndex = entries[..<index].count { !ids.contains($0.id) }
            current = nil
        }
        let doomed = entries.filter { ids.contains($0.id) }
        entries.removeAll { ids.contains($0.id) }
        selection.subtract(ids)
        played.subtract(ids)
        doomed.forEach(context.delete)
    }

    /// Makes a change, saves it and registers its undo.
    @discardableResult
    func edit<Result>(_ actionName: String, _ change: () -> Result) -> Result {
        let before = entries.map { Memento(id: $0.id, file: $0.trackerFile) }
        let result = change()
        save()
        undoManager?.registerUndo(withTarget: self) { queue in
            queue.restore(before, actionName: actionName)
        }
        undoManager?.setActionName(actionName)
        return result
    }

    /// Puts the queue back as it was. Goes through `edit`, so it can be redone.
    func restore(_ mementos: [Memento], actionName: String) {
        edit(actionName) {
            delete(Set(entries.map(\.id)).subtracting(mementos.map(\.id)))
            let existing = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
            entries = mementos.map { existing[$0.id] ?? makeEntry(for: $0.file) }
        }
    }

    /// Saves the order. Also gives new entries their permanent IDs, so this
    /// has to happen before anything holds on to an ID.
    func save() {
        for (index, entry) in entries.enumerated() where entry.position != index {
            entry.position = index
        }
        do {
            try context.save()
        } catch {
            Self.logger.error("Couldn't save the queue: \(error)")
        }
        saveCurrentIndex()
    }

    func saveCurrentIndex() {
        defaults.set(currentIndex, forKey: DefaultsKey.currentIndex)
    }
}
