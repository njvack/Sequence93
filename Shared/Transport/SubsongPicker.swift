import SwiftUI

/// Chooses which piece of music in the loaded file to play. Only worth
/// showing when there's more than one.
struct SubsongPicker: View {
    let player: QueuePlayer

    var body: some View {
        Picker("Subsong", selection: Binding(get: { player.session.subsongIndex }, set: player.selectSubsong)) {
            ForEach(player.session.subsongs) { subsong in
                Text(label(for: subsong)).tag(subsong.index)
            }
        }
    }

    private func label(for subsong: Subsong) -> String {
        let title = subsong.name.map { "\(subsong.index + 1). \($0)" } ?? subsong.title
        guard let seconds = subsong.durationSeconds else {
            return title
        }
        let length = Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
        return "\(title) (\(length))"
    }
}

/// The toolbar's menu: which subsong this is, and the others to choose from.
struct SubsongMenu: View {
    let player: QueuePlayer

    var body: some View {
        Menu("Subsong \(player.session.subsongIndex + 1)/\(player.session.subsongs.count)") {
            SubsongPicker(player: player)
                .pickerStyle(.inline)
                .labelsHidden()
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .controlSize(.small)
        .help("This file has several pieces of music. Choose which one to play.")
    }
}
