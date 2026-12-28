import Foundation
import Testing
@testable import Sequence93

struct PlaylistFileTests {
    private let hash = String(repeating: "ab", count: 16)

    @Test func whatIsWrittenIsReadBack() {
        let file = PlaylistFile(version: 1, id: "some-id", name: "Güte/Night", songs: [
            PlaylistFile.Song(key: hash, path: "../Songs/#1 hit.mod", title: "One, two"),
            PlaylistFile.Song(key: "path:/Music/b.xm", path: "/Music/b.xm", title: "b"),
        ])
        #expect(PlaylistFile(text: file.text) == file)
        #expect(file.text.hasPrefix("#EXTM3U\n#PLAYLIST:Güte/Night\n#SEQ93-VERSION:1\n#SEQ93-ID:some-id\n"))
        #expect(PlaylistFile.fileName(for: "Güte/Night") == "Güte-Night")
    }

    @Test func otherPlayersFilesCanBeRead() {
        let file = PlaylistFile(text: "\u{FEFF}#EXTM3U\r\n#EXTINF:183,Space Debris\r\n..\\Songs\\debris.mod\r\n\r\nplain.xm\r\n")
        #expect(file.id == nil)
        #expect(file.songs.map(\.title) == ["Space Debris", "plain.xm"])
        #expect(file.songs.map(\.key) == ["path:..\\Songs\\debris.mod", "path:plain.xm"])
    }

    @Test func aNewerFormatIsNotWritable() {
        #expect(!PlaylistFile(text: "#EXTM3U\n#SEQ93-VERSION:2\n").isWritable)
    }

    @Test(arguments: [
        // base, ours, theirs, merged, conflict
        ("abc", "abc", "abc", "abc", false),
        ("abc", "abcd", "abc", "abcd", false),
        ("abc", "abc", "xabc", "xabc", false),
        ("abc", "abcd", "abce", "abced", false),
        ("abc", "ac", "abcd", "acd", false),
        ("abc", "cab", "abcd", "cdab", false),
        ("abc", "axbc", "cba", "cbax", false),
        ("abc", "cab", "cba", "cba", true),
        ("abc", "cab", "cab", "cab", false),
        ("aab", "ab", "aabc", "abc", false),
        ("", "ab", "bc", "abc", false),
        ("abc", "", "abc", "", false),
    ])
    func editsAreMerged(base: String, ours: String, theirs: String, merged: String, isConflict: Bool) {
        let merge = PlaylistMerge(base: base.map(String.init), ours: ours.map(String.init), theirs: theirs.map(String.init))
        #expect(merge.songs.sorted() == merged.map(String.init).sorted())
        #expect(merge.isOrderConflict == isConflict)
        if merged.count < 4 {
            #expect(merge.songs.joined() == merged)
        }
    }
}
