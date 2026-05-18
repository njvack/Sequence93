import SwiftData

@Model
final class Playlist {
    var name: String?
    @Relationship(deleteRule: .cascade) var entries: [PlaylistEntry] = []

    init(name: String? = nil) {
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
