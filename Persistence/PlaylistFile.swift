import Foundation

/// A playlist as a file in the songs folder: extended M3U, with comments that
/// other players ignore. See docs/library-folder.md for the format.
nonisolated struct PlaylistFile: Hashable, Sendable {
    /// One line of the playlist. A song is known by its content hash. One that
    /// only has a path, from another player, is known by that until we find it.
    struct Song: Hashable, Sendable {
        /// The content hash, or `pathPrefix` and the path.
        let key: String
        /// As in the file: relative to the playlists' folder, or absolute.
        let path: String
        let title: String
    }

    static let folderName = "Playlists"
    static let fileExtension = "m3u8"
    /// The newest version of the format this app writes.
    static let currentVersion = 1
    static let pathPrefix = "path:"

    let version: Int
    /// Nil if another player made it.
    let id: String?
    let name: String?
    let songs: [Song]

    /// False for files from a newer app, which could have things in them that
    /// we'd lose.
    var isWritable: Bool { version <= Self.currentVersion }

    var text: String {
        var lines = ["#EXTM3U"]
        if let name {
            lines.append(Tag.name + Self.oneLine(name))
        }
        lines.append("\(Tag.version)\(version)")
        if let id {
            lines.append(Tag.id + id)
        }
        for song in songs {
            // -1 is the format's "length unknown".
            lines.append("\(Tag.info)-1,\(Self.oneLine(song.title))")
            if !song.key.hasPrefix(Self.pathPrefix) {
                lines.append(Tag.hash + song.key)
            }
            lines.append(Self.oneLine(song.path))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// A name that can be a file name everywhere.
    static func fileName(for name: String) -> String {
        let safe = name
            .components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|").union(.controlCharacters))
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        // One starting with a dot would be hidden.
        return safe.isEmpty || safe.hasPrefix(".") ? "_\(safe)" : safe
    }

    private enum Tag {
        static let name = "#PLAYLIST:"
        static let info = "#EXTINF:"
        static let version = "#SEQ93-VERSION:"
        static let id = "#SEQ93-ID:"
        static let hash = "#SEQ93-SHA256:"
    }

    /// A line break in a title or path would start a new entry.
    private static func oneLine(_ string: String) -> String {
        string.components(separatedBy: .newlines).joined(separator: " ")
    }

    private static func isHash(_ string: String) -> Bool {
        string.count == 64 && string.allSatisfy { "0123456789abcdef".contains($0) }
    }
}

extension PlaylistFile {
    nonisolated init(text: String) {
        var version = Self.currentVersion
        var id: String?
        var name: String?
        var songs: [Song] = []
        var title: String?
        var hash: String?
        for line in text.components(separatedBy: .newlines) {
            let line = line.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}\r"))
            func value(of tag: String) -> String? {
                line.hasPrefix(tag) ? line.dropFirst(tag.count).trimmingCharacters(in: .whitespaces) : nil
            }
            if let value = value(of: Tag.version) {
                version = Int(value) ?? version
            } else if let value = value(of: Tag.id) {
                id = value.isEmpty ? nil : value
            } else if let value = value(of: Tag.name) {
                name = value.isEmpty ? nil : value
            } else if let value = value(of: Tag.info) {
                title = value.firstIndex(of: ",").map { String(value[value.index(after: $0)...]) }
            } else if let value = value(of: Tag.hash) {
                hash = Self.isHash(value) ? value : nil
            } else if !line.hasPrefix("#"), !line.trimmingCharacters(in: .whitespaces).isEmpty {
                songs.append(Song(
                    key: hash ?? Self.pathPrefix + line,
                    path: line,
                    title: title.flatMap { $0.isEmpty ? nil : $0 } ?? URL(filePath: line).lastPathComponent
                ))
                title = nil
                hash = nil
            }
        }
        self.init(version: version, id: id, name: name, songs: songs)
    }
}
