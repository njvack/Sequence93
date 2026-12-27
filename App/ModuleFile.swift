import AppKit
import OpenMPTKit
import UniformTypeIdentifiers

/// Which files the app opens, how it finds them, and the panel that picks them.
nonisolated enum ModuleFile {
    /// Content types for libopenmpt's supported extensions, for the open
    /// panel. `UTType(filenameExtension:)` can return nil, so unknown ones are
    /// dropped rather than force-unwrapped.
    static let contentTypes: [UTType] = Module.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    /// Whether libopenmpt plays files with `url`'s extension (case-insensitive).
    static func isSupported(_ url: URL) -> Bool {
        Module.isExtensionSupported(url.pathExtension)
    }

    /// The modules among `urls`, looking inside folders. Files the app can't
    /// play are left out. Keeps the given order, with each folder's contents
    /// sorted the way Finder sorts names.
    static func modules(in urls: [URL]) -> [URL] {
        urls.flatMap { url in
            url.hasDirectoryPath ? modules(inFolder: url) : [url].filter(isSupported)
        }
    }

    private static func modules(inFolder folder: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: folder,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }
        return enumerator
            .compactMap { $0 as? URL }
            .filter(isSupported)
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// Runs a modal open panel for module files and folders of them. Returns
    /// an empty array if cancelled.
    @MainActor
    static func chooseWithOpenPanel() -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = contentTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.message = String(localized: "Choose modules, or folders of modules, to add to the queue.")
        guard panel.runModal() == .OK else {
            return []
        }
        return panel.urls
    }
}
