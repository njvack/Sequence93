import Foundation
import SwiftData

@Model
final class TrackerFile {
    #Index<TrackerFile>([\.contentHash])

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
    /// Decibels the user has added to this song, or nil if they haven't.
    var volumeOffset: Int?
    /// When each of these settings was last changed, on any device, or nil if
    /// it never was. For `SettingsSync`.
    var loopChanged: Date?
    var stereoSeparationChanged: Date?
    var volumeOffsetChanged: Date?
    /// How loud the file is, or nil until it's measured. Read and write them
    /// through `loudness`.
    var loudnessIntegrated: Double?
    var loudnessPeak: Double?

    init(contentHash: String, displayName: String, moduleTitle: String? = nil) {
        self.contentHash = contentHash
        self.displayName = displayName
        self.moduleTitle = moduleTitle
    }
}

extension TrackerFile {
    var loudness: Loudness? {
        get {
            guard let loudnessIntegrated, let loudnessPeak else {
                return nil
            }
            return Loudness(integrated: loudnessIntegrated, peak: loudnessPeak)
        }
        set {
            loudnessIntegrated = newValue?.integrated
            loudnessPeak = newValue?.peak
        }
    }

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
