import Foundation

/// How bookmarks to the user's files are made and resolved.
nonisolated enum BookmarkOptions {
    static let folder: URL.BookmarkCreationOptions = .withSecurityScope
    static let song: URL.BookmarkCreationOptions = [.withSecurityScope, .securityScopeAllowOnlyReadAccess]
    static let resolving: URL.BookmarkResolutionOptions = .withSecurityScope
    /// Without asking the user to connect to a server or a disk.
    static let resolvingQuietly: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI, .withoutMounting]
}
