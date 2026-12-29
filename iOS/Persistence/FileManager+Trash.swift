import Foundation

nonisolated extension FileManager {
    /// Deletes the file where there's no Trash, which iOS only has in some
    /// places, such as iCloud Drive.
    func moveToTrash(_ url: URL) throws {
        do {
            try trashItem(at: url, resultingItemURL: nil)
        } catch CocoaError.featureUnsupported {
            try removeItem(at: url)
        }
    }
}
