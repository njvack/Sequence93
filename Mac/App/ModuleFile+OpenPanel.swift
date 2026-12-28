import AppKit
import UniformTypeIdentifiers

extension ModuleFile {
    /// Runs a modal open panel for module files and folders of them. Returns
    /// an empty array if cancelled.
    @MainActor
    static func chooseWithOpenPanel() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = contentTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.message = String(localized: "Choose modules, or folders of modules, to add.")
        guard panel.runModal() == .OK else {
            return []
        }
        return panel.urls
    }
}
