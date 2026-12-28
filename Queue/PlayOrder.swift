import Foundation
import Observation

/// Which list is playing, which of its songs is current, and what comes next.
@Observable
final class PlayOrder {
    private(set) var list: SongList
    /// The entry that is loaded in the player. It may have been removed from
    /// the list since; see `current`.
    private(set) var currentID: SongEntry.ID?
    /// Entries played in this pass through the list.
    private(set) var played: Set<SongEntry.ID> = []

    var repeatMode: RepeatMode {
        didSet { defaults.set(repeatMode.rawValue, forKey: DefaultsKey.repeatMode) }
    }

    var isShuffled: Bool {
        didSet { defaults.set(isShuffled, forKey: DefaultsKey.isShuffled) }
    }

    @ObservationIgnored private let defaults: UserDefaults
    /// When the current entry is removed it keeps playing. This is where it
    /// was, so "next" carries on from there.
    private var removedCurrentIndex: Int?
    /// Entries played while shuffled, oldest first, for "previous".
    private var history: [SongEntry.ID] = []

    /// Picks up the list and the song that were current last time.
    init(playlists: PlaylistStore, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        repeatMode = defaults.string(forKey: DefaultsKey.repeatMode).flatMap(RepeatMode.init) ?? .off
        isShuffled = defaults.bool(forKey: DefaultsKey.isShuffled)

        // Versions that only had a queue didn't store which list it was.
        let playing = playlists.list(withID: defaults.string(forKey: DefaultsKey.listID) ?? SongList.queueID)
        list = playing ?? playlists.queue
        if let playing,
           let index = defaults.object(forKey: DefaultsKey.currentIndex) as? Int,
           playing.entries.indices.contains(index) {
            currentID = playing.entries[index].id
        }
        list.delegate = self
    }

    /// The current entry, or nil if there isn't one or it has been removed.
    var current: SongEntry? {
        list.entries.first { $0.id == currentID }
    }

    /// Makes `entry` of `list` the current one and marks it played. Pass
    /// `isGoingBack` for an entry from `takeEntryBeforeCurrent()`, so that going
    /// back twice doesn't return to where you started.
    func setCurrent(_ entry: SongEntry, in list: SongList, isGoingBack: Bool = false) {
        if list !== self.list {
            self.list.delegate = nil
            self.list = list
            list.delegate = self
            currentID = nil
            startNewPass()
        }
        if let currentID, currentID != entry.id, !isGoingBack {
            history.append(currentID)
        }
        currentID = entry.id
        removedCurrentIndex = nil
        played.insert(entry.id)
        saveCurrent()
    }

    /// What plays after the current entry, or nil at the end of the list.
    /// Shuffled, this is a random pick, so ask once per change of song.
    func entryAfterCurrent() -> SongEntry? {
        if isShuffled {
            let others = list.entries.filter { $0.id != currentID }
            if let unplayed = others.filter({ !played.contains($0.id) }).randomElement() {
                return unplayed
            }
            guard repeatMode == .all else {
                return nil
            }
            return others.randomElement() ?? list.entries.first
        }
        if list.entries.indices.contains(nextIndex) {
            return list.entries[nextIndex]
        }
        return repeatMode == .all ? list.entries.first : nil
    }

    var hasNext: Bool {
        if repeatMode == .all {
            return !list.entries.isEmpty
        }
        if isShuffled {
            return list.entries.contains { $0.id != currentID && !played.contains($0.id) }
        }
        return list.entries.indices.contains(nextIndex)
    }

    /// Whether every entry has been played, so the next song starts a new pass.
    var isPassComplete: Bool {
        isShuffled
            ? list.entries.allSatisfy { played.contains($0.id) || $0.id == currentID }
            : !list.entries.indices.contains(nextIndex)
    }

    /// Forgets what has been played, to start a new pass.
    func startNewPass() {
        played = []
        history = []
    }

    /// What played before the current entry, or nil if there's nothing to go
    /// back to. Shuffled, this goes back through what was actually played.
    func takeEntryBeforeCurrent() -> SongEntry? {
        if isShuffled {
            while let id = history.popLast() {
                if let entry = list.entries.first(where: { $0.id == id }) {
                    return entry
                }
            }
            return nil
        }
        let index = (currentIndex ?? removedCurrentIndex ?? 0) - 1
        if list.entries.indices.contains(index) {
            return list.entries[index]
        }
        return repeatMode == .all ? list.entries.last : nil
    }
}

// MARK: - SongListDelegate

extension PlayOrder: SongListDelegate {
    func songList(_ list: SongList, didChangeFrom oldEntries: [SongEntry]) {
        let remaining = Set(list.entries.map(\.id))
        if let currentID, remaining.contains(currentID) {
            removedCurrentIndex = nil
        } else if let index = oldEntries.firstIndex(where: { $0.id == currentID }) {
            removedCurrentIndex = oldEntries[..<index].count { remaining.contains($0.id) }
        }
        saveCurrent()
    }
}

// MARK: - Private

private extension PlayOrder {
    enum DefaultsKey {
        static let repeatMode = "repeatMode"
        static let isShuffled = "isShuffled"
        static let listID = "playingPlaylist"
        static let currentIndex = "currentQueueIndex"
    }

    var currentIndex: Int? {
        list.entries.firstIndex { $0.id == currentID }
    }

    var nextIndex: Int {
        currentIndex.map { $0 + 1 } ?? removedCurrentIndex ?? 0
    }

    func saveCurrent() {
        defaults.set(list.id, forKey: DefaultsKey.listID)
        defaults.set(currentIndex, forKey: DefaultsKey.currentIndex)
    }
}
