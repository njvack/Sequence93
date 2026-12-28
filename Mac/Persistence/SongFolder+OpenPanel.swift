import AppKit

extension SongFolder {
    /// Runs a modal open panel for a folder. Returns nil if cancelled.
    static func chooseWithOpenPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = String(localized: "Choose a folder for your songs. One in iCloud Drive is shared with your other devices.")
        guard panel.runModal() == .OK else {
            return nil
        }
        return panel.url
    }
}
