import Foundation
import SwiftData
@testable import Sequence93

/// Small, valid ProTracker MODs built in memory: four channels, one empty
/// pattern (7.68 seconds) and, unless asked for, no sample data.
enum Fixtures {
    /// With `jumpsBack`, the last row jumps to the start, so the song loops.
    /// With `loopedSample`, the first channel plays those signed 8-bit frames
    /// (an even number of them) as sample 1 from the first row.
    static func mod(title: String, jumpsBack: Bool = false, loopedSample: [UInt8] = []) -> Data {
        func ascii(_ string: String, _ count: Int) -> [UInt8] {
            let bytes = Array(string.utf8.prefix(count))
            return bytes + [UInt8](repeating: 0, count: count - bytes.count)
        }
        let emptySample = ascii("", 22) + [0, 0, 0, 0, 0, 0, 0, 1]
        let orders = [UInt8](repeating: 0, count: 128)
        var pattern = [UInt8](repeating: 0, count: 64 * 4 * 4)
        if jumpsBack {
            pattern[63 * 4 * 4 + 2] = 0x0B  // position jump to order 0
        }

        if !loopedSample.isEmpty {
            pattern[0...2] = [0x01, 0xAC, 0x10]  // C-2, sample 1
        }

        var data = Data(ascii(title, 20))
        if loopedSample.isEmpty {
            data.append(contentsOf: emptySample)
        } else {
            let words = loopedSample.count / 2
            let length = [UInt8(words >> 8), UInt8(words & 0xFF)]
            // Length, finetune, volume, loop start, loop length.
            data.append(contentsOf: ascii("", 22) + length + [0, 64, 0, 0] + length)
        }
        for _ in 1..<31 {
            data.append(contentsOf: emptySample)
        }
        data.append(contentsOf: [1, 127])  // song length, restart byte
        data.append(contentsOf: orders)
        data.append(contentsOf: ascii("M.K.", 4))
        data.append(contentsOf: pattern)
        data.append(contentsOf: loopedSample)
        return data
    }

    static func folder() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// An empty in-memory store. Keep it for as long as its context is used.
    static func container() throws -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(
            for: TrackerFile.self, Playlist.self, PlaylistEntry.self, TrackerFileData.self, TrackerFileLocal.self,
            PlaylistDraft.self,
            configurations: configuration
        )
    }

    /// Defaults that nothing else has written to.
    static func defaults() -> UserDefaults {
        UserDefaults(suiteName: "Sequence93Tests.\(UUID().uuidString)")!
    }
}
