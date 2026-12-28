import Foundation
import SwiftData

/// The library's own copy of a module file, so that a song outlives the
/// original. Apart from `TrackerFile`, so that listing songs doesn't read them.
/// Found by content hash rather than a relationship: when syncing arrives,
/// either record can turn up first.
@Model
final class TrackerFileData {
    var contentHash: String = ""
    /// The whole file. Nil if only the rest of the record has arrived.
    @Attribute(.externalStorage) var data: Data?

    init(contentHash: String, data: Data) {
        self.contentHash = contentHash
        self.data = data
    }
}
