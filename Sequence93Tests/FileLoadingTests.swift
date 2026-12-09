import Foundation
import Testing
@testable import Sequence93

struct ModuleFileTests {
    @Test func coversTheCommonTrackerFormats() {
        for ext in ["mod", "s3m", "xm", "it"] {
            #expect(ModuleFile.isSupported(URL(filePath: "/tmp/song.\(ext)")))
        }
    }

    @Test func extensionMatchIsCaseInsensitive() {
        #expect(ModuleFile.isSupported(URL(filePath: "/tmp/SONG.MOD")))
        #expect(ModuleFile.isSupported(URL(filePath: "/tmp/Song.Xm")))
    }

    @Test func rejectsOtherFiles() {
        #expect(!ModuleFile.isSupported(URL(filePath: "/tmp/notes.txt")))
        #expect(!ModuleFile.isSupported(URL(filePath: "/tmp/no-extension")))
    }

    @Test func openPanelTypesIncludeMoreThanMOD() {
        #expect(ModuleFile.contentTypes.count > 1)
    }
}

@MainActor
struct PlayerSessionLoadErrorTests {
    /// A file with a supported extension whose contents aren't a module.
    private func garbageModule() throws -> URL {
        let url = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).mod")
        try Data("not a tracker module".utf8).write(to: url)
        return url
    }

    @Test func openRecordsLoadFailure() throws {
        let url = try garbageModule()
        defer { try? FileManager.default.removeItem(at: url) }
        let session = PlayerSession()

        session.open(url)

        guard case .loadFailed(let failedURL, _) = session.loadError else {
            Issue.record("expected .loadFailed, got \(String(describing: session.loadError))")
            return
        }
        #expect(failedURL == url)
        #expect(session.info == nil)
    }

    @Test func dropWithNoSupportedFileRecordsUnsupported() {
        let session = PlayerSession()
        let url = URL(filePath: "/tmp/notes.txt")

        session.open(dropped: [url])

        guard case .unsupportedFile(let failedURL) = session.loadError else {
            Issue.record("expected .unsupportedFile, got \(String(describing: session.loadError))")
            return
        }
        #expect(failedURL == url)
    }

    @Test func dropSkipsUnsupportedFilesAndOpensTheFirstModule() throws {
        let module = try garbageModule()
        defer { try? FileManager.default.removeItem(at: module) }
        let session = PlayerSession()

        session.open(dropped: [URL(filePath: "/tmp/notes.txt"), module])

        // The module is garbage, so it fails to load, but the error names it:
        // the .txt was skipped rather than reported.
        #expect(session.loadError?.url == module)
    }

    @Test func emptyDropDoesNothing() {
        let session = PlayerSession()
        session.open(dropped: [])
        #expect(session.loadError == nil)
    }
}
