import SwiftUI

/// Where the song is, and a slider to move it.
struct Scrubber: View {
    let player: QueuePlayer
    let duration: Double

    /// Where the thumb is while it's being dragged. The song only moves when
    /// it's let go.
    @State private var dragged: Double?

    var body: some View {
        HStack(spacing: 6) {
            Text(time(position))
            Slider(value: value, in: 0...max(duration, 1)) {
                Text("Position")
            } onEditingChanged: { isEditing in
                if isEditing {
                    dragged = position
                } else if let target = dragged {
                    dragged = nil
                    player.seek(toSeconds: target)
                }
            }
            .labelsHidden()
            .controlSize(.mini)
            .accessibilityValue(Text("\(time(position)) of \(time(duration))"))
            Text(time(duration))
        }
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
    }

    private var position: Double {
        dragged ?? min(Double(player.session.elapsedSeconds), duration)
    }

    private var value: Binding<Double> {
        Binding(get: { position }, set: { dragged = $0 })
    }

    private func time(_ seconds: Double) -> String {
        Duration.seconds(seconds.rounded(.down)).formatted(.time(pattern: .minuteSecond))
    }
}
