import AppKit
import UniformTypeIdentifiers

/// Which files the app offers to open, and the panel that opens them.
nonisolated enum ModuleFile {
    /// File extensions libopenmpt can play, lowercase.
    ///
    /// Hard-coded until OpenMPTKit exposes libopenmpt's own list
    /// (njvack/OpenMPTKit#12).
    static let extensions: Set<String> = [
        "mod", "s3m", "xm", "it", "mptm", "mo3", "mtm", "umx",
        "669", "amf", "ams", "dbm", "dmf", "dsm", "far", "gdm",
        "imf", "j2b", "mdl", "med", "okta", "psm", "ptm", "stm",
        "ult", "wow", "sfx", "sfx2", "fc", "fc13", "fc14",
    ]

    /// Content types for `extensions`. `UTType(filenameExtension:)` can return
    /// nil, so unknown ones are dropped rather than force-unwrapped.
    static let contentTypes: [UTType] = extensions.sorted().compactMap { UTType(filenameExtension: $0) }

    /// Whether `url`'s extension is one libopenmpt plays (case-insensitive).
    static func isSupported(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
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
