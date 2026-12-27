import CryptoKit
import Foundation
import OpenMPTKit

/// What the library needs to know about a module file, read in one go.
nonisolated struct ModuleFileContents: Sendable {
    let contentHash: String
    let fileName: String
    let title: String?
    let bookmark: Data

    /// Reads and parses the file. Throws if libopenmpt can't load it. Off the
    /// main actor because hashing and parsing a big module takes a while.
    @concurrent
    static func read(_ url: URL) async throws -> ModuleFileContents {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        let data = try Data(contentsOf: url)
        let title = try Module(data: data).title.trimmingCharacters(in: .whitespacesAndNewlines)
        return ModuleFileContents(
            contentHash: hash(data),
            fileName: url.lastPathComponent,
            title: title.isEmpty ? nil : title,
            bookmark: try bookmark(for: url)
        )
    }

    /// Lower-case hex SHA-256.
    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
    }
}
