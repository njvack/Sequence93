import SwiftData

@Model
final class TrackerFile {
    var contentHash: String = ""
    var displayName: String = ""
    var moduleTitle: String?
    /// This song's own loop settings, or all nil to use the default. Read and
    /// write them through `loopSettings`.
    var loopsForever: Bool?
    var loopRepeats: Int?
    var loopFadeSeconds: Double?
    /// This song's own stereo separation in percent, or nil to use the default.
    var stereoSeparation: Int?

    init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
        self.contentHash = contentHash
        self.displayName = displayName
        self.moduleTitle = moduleTitle
    }
}

extension TrackerFile {
    var loopSettings: LoopSettings? {
        get {
            guard let loopsForever, let loopRepeats, let loopFadeSeconds else {
                return nil
            }
            return LoopSettings(loopsForever: loopsForever, repeats: loopRepeats, fadeSeconds: loopFadeSeconds)
        }
        set {
            loopsForever = newValue?.loopsForever
            loopRepeats = newValue?.repeats
            loopFadeSeconds = newValue?.fadeSeconds
        }
    }
}
