import CryptoKit
import Foundation
import OpenMPTKit

/// What the library needs to know about a module file, read in one go.
nonisolated struct ModuleFileContents: Sendable {
    let contentHash: String
    let fileName: String
    let title: String?
    let data: Data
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
            data: data,
            bookmark: try bookmark(for: url)
        )
    }

    /// The file at `url`, if it's still the one with `hash`. Nil if something
    /// else has been saved there.
    @concurrent
    static func data(at url: URL, matching hash: String) async throws -> Data? {
        let data = try data(at: url)
        return self.hash(data) == hash ? data : nil
    }

    static func data(at url: URL) throws -> Data {
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try Data(contentsOf: url)
    }

    /// Lower-case hex MD5, because that's what module archives look songs up by.
    /// It only identifies files; it's no protection against tampering.
    static func hash(_ data: Data) -> String {
        Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func bookmark(for url: URL) throws -> Data {
        try url.bookmarkData(options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess])
    }
}
