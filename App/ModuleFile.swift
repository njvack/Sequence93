import AppKit
import OpenMPTKit
import UniformTypeIdentifiers

/// Which files the app offers to open, and the panel that opens them.
nonisolated enum ModuleFile {
    /// Content types for libopenmpt's supported extensions, for the open
    /// panel. `UTType(filenameExtension:)` can return nil, so unknown ones are
    /// dropped rather than force-unwrapped.
    static let contentTypes: [UTType] = Module.supportedExtensions.compactMap { UTType(filenameExtension: $0) }

    /// Whether libopenmpt plays files with `url`'s extension (case-insensitive).
    static func isSupported(_ url: URL) -> Bool {
        Module.isExtensionSupported(url.pathExtension)
    }

    /// Runs a modal open panel for one module file. Returns nil if cancelled.
    @MainActor
    static func chooseWithOpenPanel() -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = contentTypes
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }
}

/// Errors shown to the user.
nonisolated enum AppError: LocalizedError {
    case loadFailed(url: URL, underlying: any Error)
    case unsupportedFile(url: URL)

    /// The file the error is about.
    var url: URL {
        switch self {
        case .loadFailed(let url, _), .unsupportedFile(let url): url
        }
    }

    var errorDescription: String? {
        "\(url.lastPathComponent): \(failureReason ?? "")"
    }

    var failureReason: String? {
        switch self {
        case .loadFailed(_, let error): error.localizedDescription
        case .unsupportedFile: "This isn’t a file type Sequence93 can play."
        }
    }
}
