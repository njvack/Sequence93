import Foundation

/// Errors shown to the user.
nonisolated enum AppError: LocalizedError {
    case loadFailed(url: URL, underlying: any Error)
    case unsupportedFile(url: URL)
    /// Several files in one batch couldn't be added.
    case severalFailed(names: [String])
    /// A queued file has been deleted or is on a disk that isn't connected.
    case missingFile(name: String)
    case audioUnavailable(underlying: any Error)

    /// Headline for an alert.
    var title: String {
        switch self {
        case .loadFailed(let url, _), .unsupportedFile(let url):
            String(localized: "Can’t open “\(url.lastPathComponent)”")
        case .severalFailed(let names):
            String(localized: "\(names.count) files couldn’t be opened")
        case .missingFile(let name):
            String(localized: "Can’t find “\(name)”")
        case .audioUnavailable:
            String(localized: "Can’t play audio")
        }
    }

    /// The one file the error is about, if there is one.
    var fileName: String? {
        switch self {
        case .loadFailed(let url, _), .unsupportedFile(let url): url.lastPathComponent
        case .missingFile(let name): name
        case .severalFailed, .audioUnavailable: nil
        }
    }

    var errorDescription: String? {
        "\(title): \(failureReason ?? "")"
    }

    var failureReason: String? {
        switch self {
        case .loadFailed(_, let error), .audioUnavailable(let error):
            error.localizedDescription
        case .unsupportedFile:
            String(localized: "This isn’t a file type Sequence93 can play.")
        case .severalFailed(let names):
            names.prefix(5).joined(separator: "\n") + (names.count > 5 ? "\n…" : "")
        case .missingFile:
            String(localized: "It may have been deleted, or be on a disk that isn’t connected.")
        }
    }
}
