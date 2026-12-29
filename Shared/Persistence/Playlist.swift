import Foundation
import SwiftData

/// A playlist. The one without a name is the queue.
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
