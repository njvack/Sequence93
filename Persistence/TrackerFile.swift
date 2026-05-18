import SwiftData

@Model
final class TrackerFile {
    var contentHash: String = ""
    var displayName: String = ""
    var moduleTitle: String?

    init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
        self.contentHash = contentHash
        self.displayName = displayName
        self.moduleTitle = moduleTitle
    }
}
