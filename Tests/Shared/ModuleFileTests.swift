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
