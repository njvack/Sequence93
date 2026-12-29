import SwiftUI
import UniformTypeIdentifiers

/// The songs folder, whether to copy songs into it, and how much space it takes.
struct LibrarySettingsView: View {
    let player: QueuePlayer

    @State private var isChoosing = false

    var body: some View {
        @Bindable var player = player
        Form {
            Section {
                LabeledContent("Songs Folder") { folderName }
                Button("Choose…") { isChoosing = true }
                if hasFolder {
                    Button("Stop Using", role: .destructive) { player.library.forgetFolder() }
                }
            } footer: {
                Text("Keeps your songs, playlists and song settings as ordinary files. Choose the same folder in iCloud Drive as on your other devices to have them here too.")
            }
            Section {
                Toggle("Copy songs into the folder", isOn: $player.isCopyingSongs)
                    .disabled(!hasFolder)
                if let folder = player.library.folder {
                    LabeledContent("Space Used", value: Int64(folder.size), format: .byteCount(style: .file))
                    LabeledContent("Songs", value: folder.songCount, format: .number)
                    if !folder.unidentified.isEmpty {
                        LabeledContent("Not Downloaded", value: folder.unidentified.count, format: .number)
                    }
                }
            }
        }
        .task { await player.refreshFolder() }
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                Task { await player.useFolder(url) }
            }
        }
    }

    private var hasFolder: Bool { player.library.folder != nil || player.library.isFolderMissing }

    @ViewBuilder
    private var folderName: some View {
        if let folder = player.library.folder {
            Text(folder.root.lastPathComponent)
        } else if player.library.isFolderMissing {
            Label("Can’t be found", systemImage: "exclamationmark.triangle")
        } else {
            Text("None")
        }
    }
}
