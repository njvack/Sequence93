import Foundation

/// How bookmarks to the user's files are made and resolved.
///
/// iOS has no options for security scope: any bookmark to a file the user picked
/// has it.
nonisolated enum BookmarkOptions {
    static let folder: URL.BookmarkCreationOptions = []
    static let song: URL.BookmarkCreationOptions = []
    static let resolving: URL.BookmarkResolutionOptions = []
    /// Without asking the user to connect to a server or a disk.
    static let resolvingQuietly: URL.BookmarkResolutionOptions = []
}
