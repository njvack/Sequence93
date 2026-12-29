import AppKit
import Observation

/// The File menu's Open Recent.
@Observable
final class RecentFiles {
    private(set) var urls = NSDocumentController.shared.recentDocumentURLs

    func note(_ urls: [URL]) {
        urls.forEach(NSDocumentController.shared.noteNewRecentDocumentURL)
        self.urls = NSDocumentController.shared.recentDocumentURLs
    }

    func clear() {
        NSDocumentController.shared.clearRecentDocuments(nil)
        urls = []
    }
}
