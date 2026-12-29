import Foundation
import SwiftData
import Testing
@testable import Sequence93

/// Two libraries that share a folder, as if on two Macs with the same name.
@MainActor
struct SettingsSyncTests {
    @MainActor
    private final class Device {
        let container: ModelContainer
        let library: TrackLibrary
        let sync: SettingsSync
        let song: TrackerFile

        init(root: URL, defaults: UserDefaults = Fixtures.defaults()) throws {
            container = try Fixtures.container()
            library = TrackLibrary(
                context: container.mainContext,
                defaults: defaults,
                folderIndexURL: try Fixtures.folder().appending(path: "index")
            )
            try library.setFolder(root)
            sync = SettingsSync(library: library, defaults: defaults, deviceName: "Mac")
            song = try library.file(for: "a", orNewNamed: "a.mod", title: "A")
        }
    }

    private let root: URL
    private let mac: Device
    private let other: Device

    init() throws {
        root = try Fixtures.folder()
        mac = try Device(root: root)
        other = try Device(root: root)
    }

    private var files: [SettingsFile] {
        get throws {
            let folder = root.appending(path: "Settings")
            return try FileManager.default.contentsOfDirectory(atPath: folder.path)
                .filter { !$0.hasPrefix(".") }
                .map { try SettingsFile(data: Data(contentsOf: folder.appending(path: $0))) }
        }
    }

    @Test func theLatestChangeToEachSettingWins() async throws {
        mac.library.setStereoSeparation(40, in: mac.song)
        mac.library.setLoopSettings(LoopSettings(repeats: 5, fadeSeconds: 3), in: mac.song)
        await mac.sync.sync()
        await other.sync.sync()
        #expect(other.song.stereoSeparation == 40)
        #expect(other.song.loopSettings == LoopSettings(repeats: 5, fadeSeconds: 3))
        // It changed nothing, so it has no file.
        #expect(try files.count == 1)

        other.library.setStereoSeparation(60, in: other.song)
        other.library.setVolumeOffset(-3, in: other.song)
        await other.sync.sync()
        await mac.sync.sync()
        #expect(mac.song.stereoSeparation == 60)
        #expect(mac.song.volumeOffset == -3)
        #expect(mac.song.loopSettings?.repeats == 5)
        #expect(try files.count == 2)
    }

    @Test func goingBackToTheDefaultIsShared() async throws {
        mac.library.setStereoSeparation(40, in: mac.song)
        await mac.sync.sync()
        await other.sync.sync()
        other.library.setStereoSeparation(nil, in: other.song)
        await other.sync.sync()
        await mac.sync.sync()
        await other.sync.sync()

        #expect(mac.song.stereoSeparation == nil)
        #expect(other.song.stereoSeparation == nil)
        #expect(String(decoding: try files[0].data + files[1].data, as: UTF8.self).contains("null"))
    }

    @Test func aChangeAfterOneFromAFastClockStillCounts() async throws {
        mac.library.setStereoSeparation(40, in: mac.song)
        mac.song.stereoSeparationChanged = Date(timeIntervalSinceReferenceDate: 4_000_000_000)
        await mac.sync.sync()
        await other.sync.sync()
        other.library.setStereoSeparation(60, in: other.song)
        await other.sync.sync()
        await mac.sync.sync()

        #expect(mac.song.stereoSeparation == 60)
        #expect(other.song.stereoSeparation == 60)
    }

    @Test func nothingIsWrittenWithoutChanges() async throws {
        mac.library.setStereoSeparation(40, in: mac.song)
        await mac.sync.sync()
        let before = try files
        await mac.sync.sync()
        #expect(try files == before)

        mac.library.setVolumeOffset(2, in: mac.song)
        await mac.sync.sync()
        #expect(try files.count == 1)
        #expect(try files[0].songs["a"]?.stereoSeparation?.value == 40)
        #expect(try files[0].songs["a"]?.volumeOffset?.value == 2)
    }

    /// As when a Mac is set up from another's backup.
    @Test func aCopiedDeviceIDIsReplaced() async throws {
        let defaults = Fixtures.defaults()
        let first = try Device(root: root, defaults: defaults)
        first.library.setStereoSeparation(40, in: first.song)
        await first.sync.sync()
        let copiedDefaults = Fixtures.defaults()
        for key in ["deviceID", "lastSettingsWrite"] {
            copiedDefaults.set(defaults.string(forKey: key), forKey: key)
        }
        let copy = try Device(root: root, defaults: copiedDefaults)
        copy.library.setVolumeOffset(1, in: copy.song)
        await copy.sync.sync()
        first.library.setVolumeOffset(2, in: first.song)
        first.song.volumeOffsetChanged = copy.song.volumeOffsetChanged.map { $0 + 5 }
        await first.sync.sync()

        #expect(Set(try files.map(\.device.id)).count == 2)
        #expect(try files.count == 2)
        await copy.sync.sync()
        #expect(copy.song.volumeOffset == 2)
        #expect(copy.song.stereoSeparation == 40)
    }

    @Test func filesThatCannotBeReadAreLeftAlone() async throws {
        let defaults = Fixtures.defaults()
        defaults.set("01234567-89AB", forKey: "deviceID")
        let device = try Device(root: root, defaults: defaults)
        let url = root.appending(path: "Settings/Mac 01234567.json")
        try FileManager.default.createDirectory(at: root.appending(path: "Settings"), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        device.library.setStereoSeparation(40, in: device.song)
        await device.sync.sync()

        #expect(try Data(contentsOf: url) == Data("not json".utf8))
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "Settings").path).count == 2)
    }
}
