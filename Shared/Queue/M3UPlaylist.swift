import Foundation

/// Playlist files that other players can open.
enum M3UPlaylist {
    struct Song {
        let title: String
        let url: URL
    }

    /// Extended M3U with full paths. -1 is the format's "length unknown".
    static func text(for songs: [Song]) -> String {
        let lines = songs.flatMap { song in
            // A line break in a title would start a new entry.
            let title = song.title.components(separatedBy: .newlines).joined(separator: " ")
            return ["#EXTINF:-1,\(title)", song.url.path(percentEncoded: false)]
        }
        return (["#EXTM3U"] + lines).joined(separator: "\n") + "\n"
    }
}
