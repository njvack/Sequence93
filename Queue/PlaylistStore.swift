import Foundation
import Observation
import SwiftData

/// The queue and the named playlists, and which of them is on screen.
@Observable
final class PlaylistStore {
    /// Where opened files go. There is always exactly one.
    let queue: SongList
    /// Sorted by name.
    private(set) var playlists: [SongList] = []
    /// The list the sidebar shows, and the one menu commands edit. It isn't
    /// necessarily the one that's playing.
    var shown: SongList {
        didSet { defaults.set(shown.id, forKey: Self.shownKey) }
    }

    /// The window's undo manager.
    @ObservationIgnored weak var undoManager: UndoManager?

    private static let shownKey = "shownPlaylist"
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let defaults: UserDefaults

    init(context: ModelContext, defaults: UserDefaults = .standard) throws {
        self.context = context
        self.defaults = defaults
        let stored = try context.fetch(FetchDescriptor<Playlist>())
        let unnamed: Playlist
        if let existing = stored.first(where: { $0.name == nil }) {
            unnamed = existing
        } else {
            unnamed = Playlist()
            context.insert(unnamed)
            try context.save()
        }
        queue = try SongList(playlist: unnamed, context: context)
        shown = queue
        queue.store = self
        for playlist in stored where playlist.name != nil {
            let list = try SongList(playlist: playlist, context: context)
            list.store = self
            playlists.append(list)
        }
        sort()
        shown = list(withID: defaults.string(forKey: Self.shownKey)) ?? queue
    }

    /// The queue, then the playlists.
    var all: [SongList] { [queue] + playlists }

    func list(withID id: SongList.ID?) -> SongList? {
        all.first { $0.id == id }
    }

    /// Makes a playlist of `files`, already saved, and shows it.
    @discardableResult
    func create(named name: String, files: [TrackerFile] = []) throws -> SongList {
        let playlist = Playlist(name: name)
        context.insert(playlist)
        for (position, file) in files.enumerated() {
            let entry = PlaylistEntry(position: position, trackerFile: file)
            context.insert(entry)
            entry.playlist = playlist
        }
        try context.save()
        let list = try SongList(playlist: playlist, context: context)
        list.store = self
        playlists.append(list)
        sort()
        shown = list
        return list
    }

    func rename(_ list: SongList, to name: String) {
        guard !list.isQueue else {
            return
        }
        list.setName(name)
        sort()
    }

    /// Deletes a playlist for good. Its files stay where they are.
    func delete(_ list: SongList) {
        guard !list.isQueue else {
            return
        }
        playlists.removeAll { $0 === list }
        if shown === list {
            shown = queue
        }
        undoManager?.removeAllActions(withTarget: list)
        list.delete()
    }
}

// MARK: - Private

private extension PlaylistStore {
    func sort() {
        playlists.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }
}
