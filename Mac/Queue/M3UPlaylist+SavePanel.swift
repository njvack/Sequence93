import AppKit
import UniformTypeIdentifiers

extension M3UPlaylist {
    /// Runs a modal save panel. Returns nil if cancelled.
    static func chooseWithSavePanel(name: String) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.m3uPlaylist]
        panel.nameFieldStringValue = name
        panel.title = String(localized: "Export Playlist")
        guard panel.runModal() == .OK else {
            return nil
        }
        return panel.url
    }
}
