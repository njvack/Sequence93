import Foundation

/// Reads and writes the settings files in the library folder, off the main actor
/// because the folder may be on a slow disk.
nonisolated struct SettingsFolder: Sendable {
    let files: [SettingsFile]
    /// Of every file, including any that couldn't be read.
    let fileNames: [String]
    /// False if some haven't been downloaded or couldn't be read.
    let isComplete: Bool

    @concurrent
    static func read(in root: URL) async -> SettingsFolder {
        let folder = url(in: root)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else {
            return SettingsFolder(files: [], fileNames: [], isComplete: !FileManager.default.fileExists(atPath: folder.path))
        }
        var files: [SettingsFile] = []
        var isComplete = true
        for name in names.sorted() where !name.hasPrefix(".") && name.hasSuffix(".json") {
            let url = folder.appending(path: name)
            guard FolderScan.isDownloaded(url) else {
                try? FileManager.default.startDownloadingUbiquitousItem(at: url)
                isComplete = false
                continue
            }
            guard let data = try? Data(contentsOf: url), let file = try? SettingsFile(data: data) else {
                // Not a reason to stop writing ours: it may never be readable.
                continue
            }
            files.append(file)
        }
        return SettingsFolder(files: files, fileNames: names, isComplete: isComplete)
    }

    @concurrent
    static func write(_ file: SettingsFile, in root: URL) async throws {
        let folder = url(in: root)
        if !FileManager.default.fileExists(atPath: folder.path) {
            // Without intermediates, so a missing library folder isn't made again.
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        }
        try file.data.write(to: folder.appending(path: file.fileName), options: .atomic)
    }

    private static func url(in root: URL) -> URL {
        root.appending(path: SettingsFile.folderName, directoryHint: .isDirectory)
    }
}
