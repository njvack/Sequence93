import SwiftUI
import UniformTypeIdentifiers

extension View {
    func libraryFolderPicker(for player: QueuePlayer, isPresented: Binding<Bool>) -> some View {
        fileImporter(isPresented: isPresented, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result {
                Task { await player.useFolder(url) }
            }
        }
    }

    /// Asks for a library folder if there isn't one, until the user says no.
    func libraryFolderPrompt(for player: QueuePlayer) -> some View {
        modifier(LibraryFolderPrompt(player: player))
    }
}

private struct LibraryFolderPrompt: ViewModifier {
    let player: QueuePlayer

    @AppStorage("hasDeclinedLibraryFolder") private var hasDeclined = false
    @State private var isAsking = false
    @State private var isChoosing = false

    func body(content: Content) -> some View {
        content
            .onAppear { isAsking = !player.library.hasFolder && !hasDeclined }
            .alert("Choose a Library Folder?", isPresented: $isAsking) {
                Button("Choose…") { isChoosing = true }
                Button("Not Now", role: .cancel) { hasDeclined = true }
            } message: {
                Text("If you use Sequence93 on a Mac, choose the same folder in iCloud Drive to have your songs and playlists here. You can also do this later in Settings.")
            }
            .libraryFolderPicker(for: player, isPresented: $isChoosing)
    }
}
