import Foundation

nonisolated extension FileManager {
    func moveToTrash(_ url: URL) throws {
        try trashItem(at: url, resultingItemURL: nil)
    }
}
