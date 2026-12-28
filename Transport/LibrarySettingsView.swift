import SwiftUI

/// The Settings window's Library tab: whether to copy songs, and how much
/// space the copies take.
struct LibrarySettingsView: View {
    let player: QueuePlayer

    @State private var isConfirmingClear = false
    @State private var isClearing = false
    /// How many copies the last clear had to keep.
    @State private var keptCount = 0

    var body: some View {
        @Bindable var player = player
        Form {
            Toggle("Copy songs into the library", isOn: $player.isCopyingSongs)
            explanation("Copied songs play even if you move or delete their files. \(Image(systemName: SongRow.copiedSymbol)) marks songs that have been copied.")
            LabeledContent("Space used:") {
                if let bytes = player.copiedBytes {
                    Text("\(bytes, format: .byteCount(style: .file)) for ^[\(player.copiedSongCount) song](inflect: true)")
                } else {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            if !player.isCopyingSongs {
                Button("Clear Saved Songs…") { isConfirmingClear = true }
                    .disabled(isClearing || player.copiedSongCount == 0)
                if keptCount > 0 {
                    explanation("^[\(keptCount) song](inflect: true) kept, because the original files can’t be found or have changed.")
                }
            }
        }
        .padding(20)
        .frame(width: 420)
        .task { await player.measureCopies() }
        .onChange(of: player.isCopyingSongs) { keptCount = 0 }
        .confirmationDialog("Clear saved songs?", isPresented: $isConfirmingClear) {
            Button("Clear Saved Songs", role: .destructive, action: clear)
        } message: {
            Text("Songs will play from their original files, so they’ll stop working if you move those to another disk or delete them. Songs whose original files can’t be found now are kept.")
        }
    }

    private func explanation(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func clear() {
        isClearing = true
        Task {
            keptCount = await player.clearCopies() ?? 0
            isClearing = false
        }
    }
}
