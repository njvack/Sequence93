import AppKit

extension QueuePlayer {
    func showInFinder(_ file: TrackerFile) {
        do {
            NSWorkspace.shared.activateFileViewerSelecting([try library.url(for: file)])
        } catch {
            report(error, for: file)
        }
    }

    /// Asks where to put it, then exports `list`.
    func export(_ list: SongList) {
        if let url = M3UPlaylist.chooseWithSavePanel(name: list.title) {
            export(list, to: url)
        }
    }
}
