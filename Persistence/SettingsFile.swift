import Foundation

/// Songs' own settings as one device last changed them, as a file in the songs
/// folder. See docs/library-folder.md for the format.
nonisolated struct SettingsFile: Codable, Equatable, Sendable {
    struct Device: Codable, Equatable, Sendable {
        let id: String
        let name: String
    }

    struct Loop: Codable, Equatable, Sendable {
        let forever: Bool
        let repeats: Int
        let fadeSeconds: Double
    }

    /// A setting and when it was changed. No value means it went back to the
    /// default.
    struct Setting<Value: Codable & Equatable & Sendable>: Codable, Equatable, Sendable {
        let value: Value?
        let changed: Date

        init(value: Value?, changed: Date) {
            self.value = value
            self.changed = changed
        }

        /// Writes null rather than leaving the value out, so that people reading
        /// the file can see what it means.
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .value)
            try container.encode(changed, forKey: .changed)
        }

        /// The one that was changed last. Between two from the same second, any
        /// will do as long as every device picks the same one, so keep `other`
        /// only if it's newer.
        static func newer(_ one: Setting?, _ other: Setting?) -> Setting? {
            guard let one, let other else {
                return one ?? other
            }
            return other.changed > one.changed ? other : one
        }
    }

    struct Song: Codable, Equatable, Sendable {
        /// Only for people reading the file.
        var title: String
        var loop: Setting<Loop>?
        var stereoSeparation: Setting<Int>?
        var volumeOffset: Setting<Int>?

        /// Both songs' settings, each as it was changed last.
        func merged(with other: Song) -> Song {
            Song(
                title: title,
                loop: .newer(loop, other.loop),
                stereoSeparation: .newer(stereoSeparation, other.stereoSeparation),
                volumeOffset: .newer(volumeOffset, other.volumeOffset)
            )
        }
    }

    static let folderName = "Settings"
    static let currentVersion = 1

    let version: Int
    /// Different every time the file is written.
    let write: String
    let device: Device
    /// By content hash.
    var songs: [String: Song]

    var fileName: String { "\(PlaylistFile.fileName(for: device.name)) \(device.id.prefix(8)).json" }

    init(device: Device, songs: [String: Song]) {
        version = Self.currentVersion
        write = UUID().uuidString
        self.device = device
        self.songs = songs
    }

    init(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self = try decoder.decode(SettingsFile.self, from: data)
    }

    var data: Data {
        get throws {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            return try encoder.encode(self)
        }
    }
}
