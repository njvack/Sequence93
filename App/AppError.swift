import Foundation

/// Errors shown to the user.
nonisolated enum AppError: LocalizedError {
    case loadFailed(url: URL, underlying: any Error)
    case unsupportedFile(url: URL)
    /// Several files in one batch couldn't be added.
    case severalFailed(names: [String])
    /// A file has been deleted or is on a disk that isn't connected.
    case missingFile(name: String)
    /// A file is in iCloud and hasn't been downloaded to this device.
    case notDownloaded(name: String)
    case folderNotUsable(url: URL, underlying: any Error)
    /// Playlists were put in different orders on two devices.
    case playlistsReordered(names: [String])
    /// The library couldn't be read, so it was put aside and a new one started.
    case libraryNotOpened(movedTo: URL)
    case audioUnavailable(underlying: any Error)
    case playlistNotCreated(name: String, underlying: any Error)
    case exportFailed(name: String, underlying: any Error)
    /// The playlist was exported without songs whose files couldn't be found.
    case exportIncomplete(names: [String])

    /// Headline for an alert.
    var title: String {
        switch self {
        case .loadFailed(let url, _), .unsupportedFile(let url):
            String(localized: "Can’t open “\(url.lastPathComponent)”")
        case .severalFailed(let names):
            String(localized: "\(names.count) files couldn’t be opened")
        case .missingFile(let name):
            String(localized: "Can’t find “\(name)”")
        case .notDownloaded(let name):
            String(localized: "“\(name)” is still downloading")
        case .folderNotUsable(let url, _):
            String(localized: "Can’t use the folder “\(url.lastPathComponent)”")
        case .playlistsReordered(let names):
            names.count == 1
                ? String(localized: "“\(names[0])” was reordered on two devices")
                : String(localized: "\(names.count) playlists were reordered on two devices")
        case .libraryNotOpened:
            String(localized: "Your library couldn’t be opened")
        case .audioUnavailable:
            String(localized: "Can’t play audio")
        case .playlistNotCreated(let name, _):
            String(localized: "Can’t create “\(name)”")
        case .exportFailed(let name, _):
            String(localized: "Can’t export “\(name)”")
        case .exportIncomplete(let names):
            String(localized: "\(names.count) songs were left out")
        }
    }

    /// The one file the error is about, if there is one.
    var fileName: String? {
        switch self {
        case .loadFailed(let url, _), .unsupportedFile(let url): url.lastPathComponent
        case .missingFile(let name), .notDownloaded(let name): name
        case .folderNotUsable, .libraryNotOpened, .playlistsReordered, .severalFailed, .audioUnavailable, .playlistNotCreated, .exportFailed, .exportIncomplete: nil
        }
    }

    var errorDescription: String? {
        "\(title): \(failureReason ?? "")"
    }

    var failureReason: String? {
        switch self {
        case .loadFailed(_, let error), .audioUnavailable(let error), .playlistNotCreated(_, let error),
             .exportFailed(_, let error), .folderNotUsable(_, let error):
            error.localizedDescription
        case .unsupportedFile:
            String(localized: "This isn’t a file type Sequence93 can play.")
        case .severalFailed(let names), .exportIncomplete(let names):
            names.prefix(5).joined(separator: "\n") + (names.count > 5 ? "\n…" : "")
        case .missingFile:
            String(localized: "It may have been deleted, or be on a disk that isn’t connected.")
        case .playlistsReordered:
            String(localized: "The order from the other device was kept. No songs were lost.")
        case .libraryNotOpened(let folder):
            String(localized: "Sequence93 started a new, empty one. The old one is in \(folder.path(percentEncoded: false)). Your song files haven’t been touched.")
        case .notDownloaded:
            String(localized: "Try again in a moment.")
        }
    }
}
