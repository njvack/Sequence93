import SwiftUI

/// The Settings window's Library tab: the library folder, whether to copy songs
/// into it, and how much space it takes.
struct LibrarySettingsView: View {
    let player: QueuePlayer

    @State private var isConfirmingClear = false
    @State private var isClearing = false
    /// How many copies the last clear had to keep.
    @State private var keptCount = 0

    var body: some View {
        Form {
            folderRows
            copyingRows
            if let folder = player.library.folder {
                spaceRows(for: folder)
            }
        }
        .padding(20)
        .frame(width: 460)
        .task { await player.refreshFolder() }
        .onChange(of: player.isCopyingSongs) { keptCount = 0 }
    }

    @ViewBuilder
    private var folderRows: some View {
        LabeledContent("Library folder:") {
            VStack(alignment: .leading) {
                folderName
                HStack {
                    Button("Choose…") { choose() }
                    if player.library.hasFolder {
                        Button("Stop Using") { player.library.forgetFolder() }
                    }
                }
            }
        }
        explanation("Keeps your songs, playlists and song settings as ordinary files. Choose a folder in iCloud Drive, or anywhere else that syncs, to have them on your other devices.")
    }

    @ViewBuilder
    private var copyingRows: some View {
        @Bindable var player = player
        Toggle("Copy songs into the folder", isOn: $player.isCopyingSongs)
            .disabled(!player.library.hasFolder)
        explanation("\(Image(systemName: SongRow.inFolderSymbol)) marks songs that are in the folder.")
    }

    @ViewBuilder
    private func spaceRows(for folder: SongFolder) -> some View {
        LabeledContent("Space used:") {
            Text("\(folder.size.formatted(.byteCount(style: .file))) for ^[\(folder.songCount) song](inflect: true)")
        }
        if !folder.unidentified.isEmpty {
            explanation("^[\(folder.unidentified.count) more file](inflect: true) not downloaded to this Mac.")
        }
        if let reason = folder.unreadable.values.first {
            explanation("^[\(folder.unreadable.count) file](inflect: true) couldn’t be read: \(reason)")
        }
        if !player.isCopyingSongs {
            clearButton(for: folder)
        }
    }

    @ViewBuilder
    private var folderName: some View {
        if let folder = player.library.folder {
            Text(folder.root.lastPathComponent)
                .help(folder.root.path(percentEncoded: false))
        } else if player.library.isFolderMissing {
            Label("Can’t be found", systemImage: "exclamationmark.triangle")
        } else {
            Text("None")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func clearButton(for folder: SongFolder) -> some View {
        Button("Clear Saved Songs…") { isConfirmingClear = true }
            .disabled(isClearing || folder.copies.isEmpty)
            .confirmationDialog("Clear saved songs?", isPresented: $isConfirmingClear) {
                Button("Move to Trash", role: .destructive) { clear() }
            } message: {
                Text("This empties the folder’s Songs folder, except for songs with no other file on this Mac. If the folder syncs, they’ll go from your other devices too.")
            }
        if keptCount > 0 {
            explanation("^[\(keptCount) song](inflect: true) kept, because no other file was found.")
        }
    }

    private func explanation(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func choose() {
        guard let url = SongFolder.chooseWithOpenPanel() else {
            return
        }
        Task { await player.useFolder(url) }
    }

    private func clear() {
        isClearing = true
        Task {
            keptCount = await player.clearCopies() ?? 0
            isClearing = false
        }
    }
}
