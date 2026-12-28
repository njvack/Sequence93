import Foundation
import SwiftData

// Local-only store: device-specific data that should not sync to other devices.
@Model
final class TrackerFileLocal {
    #Index<TrackerFileLocal>([\.contentHash])

    var contentHash: String = ""
    var bookmarkData: Data?
    var lastPlayedSubsong: Int = 0
    var lastPlayedOrder: Int = 0
    var lastPlayedRow: Int = 0

    init(contentHash: String, bookmarkData: Data? = nil) {
        self.contentHash = contentHash
        self.bookmarkData = bookmarkData
    }
}
