import OpenMPTKit
import SwiftUI

/// The Player State window: what the sequencer and each voice are doing now,
/// and how that would look in the registers of the sound hardware of the day.
struct PlayerStateView: View {
    let session: PlayerSession

    var body: some View {
        Group {
            if let info = session.info {
                LiveStateView(info: info, session: session)
                    .id(ObjectIdentifier(info))
            } else {
                ContentUnavailableView("No Song", systemImage: "memorychip")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SemanticColors.bg)
        // The palette in Design/ is dark only.
        .preferredColorScheme(.dark)
    }
}

private struct LiveStateView: View {
    let info: ModuleInfo
    let session: PlayerSession

    @State private var sampleAddresses: [Int: Int] = [:]

    var body: some View {
        let table = VoiceTable(info: info, sampleAddresses: sampleAddresses)
        // Numbers changing any faster can't be read. While paused, only a
        // seek changes them.
        TimelineView(.animation(minimumInterval: session.isPlaying ? 1.0 / 30 : 1.0 / 4)) { _ in
            if let state = session.audibleState {
                VStack(spacing: 0) {
                    SequencerStrip(state: state)
                    Divider()
                    VoiceTableView(table: table, voices: state.voices)
                    Divider()
                    Text(table.footnote)
                        .font(.caption)
                        .foregroundStyle(SemanticColors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                }
            }
        }
        .task {
            if table.isPaula {
                sampleAddresses = await PaulaRegisters.sampleAddresses(in: info)
            }
        }
    }
}

private struct SequencerStrip: View {
    let state: PlaybackState

    var body: some View {
        HStack(spacing: 20) {
            item("Order", "\(state.order)")
            item("Pattern", "\(state.pattern)")
            item("Row", "\(state.row)")
            item("Tick", "\(state.tick + 1)/\(state.ticksPerRow)")
            item("Speed", "\(state.speed)")
            item("Tempo", state.tempo.formatted(.number.precision(.fractionLength(0...2))))
            item("Seconds", state.positionSeconds.formatted(.number.precision(.fractionLength(2))))
            item("Voices", "\(state.playingChannels)")
            Spacer()
        }
        .padding(8)
    }

    private func item(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .sectionHeaderStyle()
            Text(value)
                .font(Typography.stateTable)
                .foregroundStyle(SemanticColors.textPrimary)
        }
        .frame(minWidth: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One row per voice, with libopenmpt's state on the left and registers on
/// the right.
private struct VoiceTableView: View {
    let table: VoiceTable
    let voices: [VoiceState]

    var body: some View {
        let hasOPL = voices.contains { $0.opl != nil }
        ScrollView([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 2, pinnedViews: .sectionHeaders) {
                Section {
                    ForEach(Array(voices.enumerated()), id: \.element.slot) { index, voice in
                        row(voice, index: index, hasOPL: hasOPL)
                    }
                } header: {
                    header(hasOPL: hasOPL)
                }
            }
            .font(Typography.stateTable)
            .padding(.horizontal, 8)
        }
        .defaultScrollAnchor(.topLeading)
    }

    private func header(hasOPL: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 24) {
            title("", columns: "CH ")
            title("Mixer", columns: table.mixerTitles)
            title(table.isPaula ? "Paula (derived)" : "Ultrasound (derived)", columns: table.registerTitles)
            if hasOPL {
                title("AdLib OPL3 (emulated chip)", columns: table.oplTitles)
            }
        }
        .padding(.vertical, 6)
        .background(SemanticColors.bg)
    }

    private func title(_ name: LocalizedStringKey, columns: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .sectionHeaderStyle()
            Text(columns)
                .foregroundStyle(SemanticColors.textTertiary)
        }
        .fixedSize()
    }

    private func row(_ voice: VoiceState, index: Int, hasOPL: Bool) -> some View {
        HStack(spacing: 24) {
            Text(table.channelName(voice))
                .foregroundStyle(voice.channel.map(SemanticColors.channel) ?? SemanticColors.textSecondary)
            Text(table.mixerLine(voice))
                .foregroundStyle(SemanticColors.textPrimary)
            Text(table.registerLine(voice, index: index))
                .foregroundStyle(SemanticColors.cellSample)
            if hasOPL {
                Text(table.oplLine(voice))
                    .foregroundStyle(SemanticColors.cellEffect)
            }
        }
        .fixedSize()
        .opacity(voice.isActive ? 1 : 0.4)
        .accessibilityElement(children: .combine)
    }
}
