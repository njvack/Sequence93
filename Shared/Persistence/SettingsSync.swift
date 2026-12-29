import Foundation
import OSLog

/// Shares songs' own settings through the library folder. This device writes only
/// its own file and reads everyone's, so there's never a conflict.
final class SettingsSync {
    private static let deviceIDKey = "deviceID"
    private static let lastWriteKey = "lastSettingsWrite"
    private static let logger = Logger(subsystem: "vack.nate.Sequence93", category: "settings")

    private let library: TrackLibrary
    private let defaults: UserDefaults
    private let deviceName: String

    init(library: TrackLibrary, defaults: UserDefaults, deviceName: String) {
        self.library = library
        self.defaults = defaults
        self.deviceName = deviceName
    }

    /// Uses the latest change to each setting, wherever it was made, and writes
    /// down the changes made here.
    func sync() async {
        guard let folder = library.folder else {
            return
        }
        let found = await SettingsFolder.read(in: folder.root)
        guard library.folder === folder else {
            return
        }
        do {
            var latest: [String: SettingsFile.Song] = [:]
            for file in found.files {
                latest.merge(file.songs) { $0.merged(with: $1) }
            }
            var changedHere: [String: SettingsFile.Song] = [:]
            for song in try library.allFiles() {
                let shared = latest[song.contentHash]
                let ours = song.sharedSettings
                if let shared {
                    song.apply(shared)
                }
                let news = ours.newer(than: shared)
                if news.hasSettings {
                    changedHere[song.contentHash] = news
                }
            }
            library.save()
            // Our own file may be one that hasn't been downloaded.
            if !changedHere.isEmpty, found.isComplete {
                try await write(changedHere, found: found, in: folder.root)
            }
        } catch {
            Self.logger.error("Couldn't sync settings: \(error)")
        }
    }
}

// MARK: - Private

private extension SettingsSync {
    func write(_ changes: [String: SettingsFile.Song], found: SettingsFolder, in root: URL) async throws {
        var id = defaults.string(forKey: Self.deviceIDKey) ?? UUID().uuidString
        var own = found.files.filter { $0.device.id == id }
        // Written by something else that has our ID, such as a Mac that was set
        // up from this one, or by a newer version of the app.
        let lastWrite = defaults.string(forKey: Self.lastWriteKey)
        if own.contains(where: { $0.write != lastWrite || $0.version > SettingsFile.currentVersion }) {
            id = UUID().uuidString
            own = []
        }
        // Keep the name it has, so that renaming the Mac doesn't leave two files.
        var device = own.first?.device ?? SettingsFile.Device(id: id, name: deviceName)
        let songs = (own.first?.songs ?? [:]).merging(changes) { $0.merged(with: $1) }
        var file = SettingsFile(device: device, songs: songs)
        if own.isEmpty, found.fileNames.contains(file.fileName) {
            // There's one with our name that we couldn't read.
            device = SettingsFile.Device(id: UUID().uuidString, name: deviceName)
            file = SettingsFile(device: device, songs: songs)
        }
        // If we stop before the last of these, we'll only take a new ID.
        defaults.set(device.id, forKey: Self.deviceIDKey)
        try await SettingsFolder.write(file, in: root)
        defaults.set(file.write, forKey: Self.lastWriteKey)
    }
}

private extension SettingsFile.Song {
    var hasSettings: Bool { loop != nil || stereoSeparation != nil || volumeOffset != nil }

    /// Only the settings that were changed after `other`'s.
    func newer(than other: SettingsFile.Song?) -> SettingsFile.Song {
        func keep<Value>(_ ours: SettingsFile.Setting<Value>?, _ theirs: SettingsFile.Setting<Value>?) -> SettingsFile.Setting<Value>? {
            guard let ours else {
                return nil
            }
            return theirs.map { ours.changed > $0.changed } ?? true ? ours : nil
        }
        return SettingsFile.Song(
            title: title,
            loop: keep(loop, other?.loop),
            stereoSeparation: keep(stereoSeparation, other?.stereoSeparation),
            volumeOffset: keep(volumeOffset, other?.volumeOffset)
        )
    }
}

private extension TrackerFile {
    /// Settings that have ever been changed. Ones from before changes had times
    /// count as very old.
    var sharedSettings: SettingsFile.Song {
        func setting<Value>(_ value: Value?, _ changed: Date?) -> SettingsFile.Setting<Value>? {
            guard changed != nil || value != nil else {
                return nil
            }
            return SettingsFile.Setting(value: value, changed: changed ?? Date(timeIntervalSinceReferenceDate: 0))
        }
        let loop = loopSettings.map {
            SettingsFile.Loop(forever: $0.loopsForever, repeats: $0.repeats, fadeSeconds: $0.fadeSeconds)
        }
        return SettingsFile.Song(
            title: moduleTitle ?? displayName,
            loop: setting(loop, loopChanged),
            stereoSeparation: setting(stereoSeparation, stereoSeparationChanged),
            volumeOffset: setting(volumeOffset, volumeOffsetChanged)
        )
    }

    /// Takes the settings in `shared` that are newer than ours. The files may
    /// have been edited by hand, so keep the values in range.
    @MainActor func apply(_ shared: SettingsFile.Song) {
        let news = shared.newer(than: sharedSettings)
        if let loop = news.loop {
            loopSettings = loop.value.map {
                LoopSettings(
                    loopsForever: $0.forever,
                    repeats: $0.repeats.clamped(to: LoopSettings.repeatsRange),
                    fadeSeconds: $0.fadeSeconds.clamped(to: LoopSettings.fadeRange)
                )
            }
            loopChanged = loop.changed
        }
        if let separation = news.stereoSeparation {
            stereoSeparation = separation.value?.clamped(to: StereoSeparation.range)
            stereoSeparationChanged = separation.changed
        }
        if let offset = news.volumeOffset {
            volumeOffset = offset.value?.clamped(to: Loudness.offsetRange)
            volumeOffsetChanged = offset.changed
        }
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
