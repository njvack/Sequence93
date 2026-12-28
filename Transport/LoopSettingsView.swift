import OpenMPTKit
import SwiftUI

/// The toolbar popover: how the loaded song loops, and how long that makes it.
struct SongLoopSettingsView: View {
    let player: QueuePlayer

    var body: some View {
        Form {
            Picker("Looping:", selection: hasOwnSettings) {
                Text("Default").tag(false)
                Text("Just This Song").tag(true)
            }
            .pickerStyle(.segmented)
            if let settings = player.songLoopSettings {
                LoopSettingsFields(settings: Binding(
                    get: { settings },
                    set: { player.songLoopSettings = $0 }
                ))
                if player.session.subsongs.count > 1 {
                    note("These settings are for every subsong in this file.")
                }
            }
            LabeledContent("Length:") {
                SongLengthText(player: player, looping: player.looping(for: player.songLoopSettings))
            }
            if hasNoLoopPoint {
                note("This subsong has nowhere to loop back to, so it plays once.")
            }
            if player.songLoopSettings == nil {
                if player.session.timeline?.isWrittenToLoop == false, !hasNoLoopPoint {
                    note("This song ends instead of looping, so it plays once.")
                }
                ChangeDefaultButton(tab: .looping)
            }
            if player.queue.repeatMode == .one {
                note("Repeat One is on, so this song loops until you turn that off.")
            }
        }
        .padding()
        .frame(width: 400)
    }

    private var hasNoLoopPoint: Bool {
        player.session.timeline.map { $0.loopStartIndex == nil } ?? false
    }

    private var hasOwnSettings: Binding<Bool> {
        Binding(
            get: { player.songLoopSettings != nil },
            set: { player.songLoopSettings = $0 ? player.defaultLoopSettings : nil }
        )
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The Settings window's Looping tab: what songs that loop do unless they have
/// their own settings.
struct DefaultLoopSettingsView: View {
    let player: QueuePlayer

    var body: some View {
        @Bindable var player = player
        Form {
            LoopSettingsFields(settings: $player.defaultLoopSettings)
            if let title = player.songTitle, player.session.timeline?.isWrittenToLoop == true {
                LabeledContent("Length:") {
                    VStack(alignment: .leading) {
                        SongLengthText(player: player, looping: player.defaultLoopSettings.looping)
                        Text("for “\(title)”")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Text("Songs that end instead of looping play once. You can change any song from the Looping button in the toolbar.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .frame(width: 420)
    }
}

private struct LoopSettingsFields: View {
    @Binding var settings: LoopSettings

    var body: some View {
        Picker("When a song loops:", selection: $settings.loopsForever) {
            Text("Repeat, Then End").tag(false)
            Text("Loop Forever").tag(true)
        }
        if !settings.loopsForever {
            LabeledContent("Repeats:") {
                HStack {
                    Text(settings.repeats, format: .number)
                        .monospacedDigit()
                    Stepper(value: $settings.repeats, in: LoopSettings.repeatsRange) {
                        Text("Repeats")
                    }
                    .labelsHidden()
                }
            }
            LabeledContent("Fade out:") {
                HStack {
                    if settings.fadeSeconds > 0 {
                        Text(Duration.seconds(settings.fadeSeconds), format: .units(allowed: [.seconds], width: .wide))
                            .monospacedDigit()
                    } else {
                        Text("Off")
                    }
                    Stepper(value: $settings.fadeSeconds, in: LoopSettings.fadeRange) {
                        Text("Fade Out")
                    }
                    .labelsHidden()
                }
            }
        }
    }
}

/// How long the loaded song is when played with `looping`.
private struct SongLengthText: View {
    let player: QueuePlayer
    let looping: Looping

    var body: some View {
        if let seconds = player.session.timeline?.durationSeconds(looping: looping) {
            Text(Duration.seconds(seconds.rounded(.down)), format: .time(pattern: .minuteSecond))
                .monospacedDigit()
        } else if looping == .forever {
            Text("Plays until you stop it")
        } else {
            Text("Unknown")
        }
    }
}
