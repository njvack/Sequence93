import Foundation
import SwiftData

/// A playlist as it was last saved. The one without a name is the queue.
@Model
final class Playlist {
    /// The same on every device, unlike SwiftData's own ID. Empty for queues
    /// made before playlists had one.
    var identifier: String = ""
    var name: String?
    @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

    init(name: String? = nil) {
        identifier = UUID().uuidString
        self.name = name
    }
}

@Model
final class PlaylistEntry {
    var position: Int = 0
    var trackerFile: TrackerFile?
    var playlist: Playlist?

    init(position: Int, trackerFile: TrackerFile? = nil) {
        self.position = position
        self.trackerFile = trackerFile
    }
}

/// A named playlist's unsaved changes. Local-only, so that syncing only ever
/// sees what the user has saved. There isn't one if nothing has changed.
@Model
final class PlaylistDraft {
    /// The `Playlist`'s `identifier`.
    var playlistIdentifier: String = ""
    /// The content hash of every song, in order.
    var songs: [String] = []

    init(playlistIdentifier: String, songs: [String]) {
        self.playlistIdentifier = playlistIdentifier
        self.songs = songs
    }
}
