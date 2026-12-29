import SwiftUI
import OpenMPTKit

/// Above each column of the tracker grid: the sample the channel last played,
/// its effect in words, and its visuals.
struct ChannelHeaderView: View {
    let info: ModuleInfo
    /// By 1-based sample number.
    let waveforms: [Int: [Float]]
    let showsScopes: Bool
    let showsMeters: Bool
    @Environment(PlayerSession.self) private var player

    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<info.numChannels, id: \.self) { ch in
                ChannelCell(
                    index: ch,
                    effect: EffectReadout(info: info, pattern: player.patternIndex, row: player.rowIndex, channel: ch),
                    lastInstrument: player.lastInstrumentPerChannel.indices.contains(ch)
                        ? player.lastInstrumentPerChannel[ch]
                        : nil,
                    info: info,
                    waveforms: waveforms,
                    showsScope: showsScopes,
                    showsMeter: showsMeters,
                    session: player
                )
            }
        }
        // Line up with the grid's columns.
        .padding(.leading, PatternGridDrawing.rowNumWidth)
        .background(SemanticColors.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .frame(height: 0.5)
                .foregroundStyle(SemanticColors.divider)
        }
    }
}

private struct ChannelCell: View {
    let index: Int
    let effect: EffectReadout?
    let lastInstrument: Int?
    let info: ModuleInfo
    let waveforms: [Int: [Float]]
    let showsScope: Bool
    let showsMeter: Bool
    let session: PlayerSession

    var body: some View {
        let color = SemanticColors.channel(index)
        VStack(alignment: .leading, spacing: 3) {
            Text("CH \(index + 1)")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(color)
            Text(sampleName)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(SemanticColors.cellSample)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(sampleName)
            Text(effect?.text ?? "·")
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(SemanticColors.cellEffect.opacity(effect?.isCurrent == true ? 1 : 0.6))
                .lineLimit(1)
            if showsScope || showsMeter {
                ChannelVisualView(
                    channel: index,
                    waveforms: waveforms,
                    showsScope: showsScope,
                    showsMeter: showsMeter,
                    session: session
                )
                .frame(height: ChannelVisualView.height)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.06))
        .overlay(alignment: .leading) {
            Rectangle()
                .frame(width: 2)
                .foregroundStyle(color.opacity(0.5))
        }
    }

    private var sampleName: String {
        guard let idx = lastInstrument, idx > 0 else { return "·" }
        let names = info.instrumentNames.isEmpty ? info.sampleNames : info.instrumentNames
        let i = idx - 1
        guard i < names.count else { return "·" }
        let name = names[i].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "sample \(idx)" : name
    }
}
