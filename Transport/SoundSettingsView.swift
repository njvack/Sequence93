import SwiftUI

/// The toolbar popover: how the loaded song sounds.
struct SongSoundSettingsView: View {
    let player: QueuePlayer

    var body: some View {
        Form {
            Picker("Stereo:", selection: hasOwnSeparation) {
                Text("Default").tag(false)
                Text("Just This Song").tag(true)
            }
            .pickerStyle(.segmented)
            if let separation = player.songStereoSeparation {
                StereoSeparationSlider(separation: Binding(
                    get: { separation },
                    set: { player.songStereoSeparation = $0 }
                ))
            } else {
                LabeledContent("Separation:") {
                    Text(player.defaultStereoSeparation, format: .percent)
                        .monospacedDigit()
                }
                ChangeDefaultButton(tab: .sound)
            }
        }
        .padding()
        .frame(width: 380)
    }

    private var hasOwnSeparation: Binding<Bool> {
        Binding(
            get: { player.songStereoSeparation != nil },
            set: { player.songStereoSeparation = $0 ? player.defaultStereoSeparation : nil }
        )
    }
}

/// The Settings window's Sound tab: how songs sound unless they have their own
/// settings.
struct DefaultSoundSettingsView: View {
    let player: QueuePlayer

    var body: some View {
        @Bindable var player = player
        Form {
            StereoSeparationSlider(separation: $player.defaultStereoSeparation)
            Text("Many older songs put each channel all the way to the left or right, which can be tiring on headphones. At 100%, songs play as they were written. You can change any song from the Sound button in the toolbar.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 420)
    }
}

private struct StereoSeparationSlider: View {
    @Binding var separation: Int

    private static let bounds = Double(StereoSeparation.range.lowerBound)...Double(StereoSeparation.range.upperBound)

    var body: some View {
        LabeledContent("Separation:") {
            HStack {
                Text("Mono")
                    .foregroundStyle(.secondary)
                Slider(value: steppedValue, in: Self.bounds) {
                    Text("Stereo Separation")
                }
                .labelsHidden()
                .accessibilityValue(Text(separation, format: .percent))
                Text(separation, format: .percent)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
            }
        }
    }

    /// Rounded here because a slider with a `step` draws a tick mark for each.
    private var steppedValue: Binding<Double> {
        Binding(
            get: { Double(separation) },
            set: { value in
                let step = Double(StereoSeparation.step)
                let rounded = Int((value / step).rounded() * step)
                if rounded != separation {
                    separation = rounded
                }
            }
        )
    }
}
