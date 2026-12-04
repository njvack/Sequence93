import SwiftUI
import OpenMPTKit

struct ChannelHeaderView: View {
    let module: Module
    @Environment(PlayerSession.self) private var player

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<module.numChannels, id: \.self) { ch in
                ChannelCell(
                    index: ch,
                    effectLabel: effectLabel(for: ch),
                    lastInstrument: player.lastInstrumentPerChannel.indices.contains(ch)
                        ? player.lastInstrumentPerChannel[ch]
                        : nil,
                    module: module
                )
            }
        }
        .background(SemanticColors.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .frame(height: 0.5)
                .foregroundStyle(SemanticColors.divider)
        }
    }

    // TODO: replace with EffectFormatter once that type exists — will be format-aware
    // (MOD, S3M, XM, IT each have different effect sets).
    private func effectLabel(for channel: Int) -> String {
        let effect = module.cellFormatted(
            pattern: player.patternIndex,
            row: player.rowIndex,
            channel: channel,
            field: .effect
        ).trimmingCharacters(in: .whitespaces)
        let param = module.cellFormatted(
            pattern: player.patternIndex,
            row: player.rowIndex,
            channel: channel,
            field: .parameter
        ).trimmingCharacters(in: .whitespaces)
        guard !effect.isEmpty, effect != "." else { return "·" }
        return param.isEmpty ? effect : "\(effect)\(param)"
    }
}

private struct ChannelCell: View {
    let index: Int
    let effectLabel: String
    let lastInstrument: Int?
    let module: Module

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
            Text(effectLabel)
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(SemanticColors.cellEffect)
                .lineLimit(1)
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
        let names = module.numInstruments > 0 ? module.instrumentNames : module.sampleNames
        let i = idx - 1
        guard i < names.count else { return "·" }
        let name = names[i].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "sample \(idx)" : name
    }
}

// MARK: - Effect label strings
//
// Preserved from the SwiftMod era. Will be revived as a proper EffectFormatter
// protocol with per-format implementations (MOD/ProTracker, S3M, XM, IT).
// Each format family has a different effect set so a single switch won't suffice.
//
// private func effectLabelString(_ effect: Effect?) -> String {
//     switch effect {
//     case .none:                             return "·"
//     case .arpeggio(let x, let y):           return "arp \(x)/\(y)"
//     case .slideUp:                          return "slide ↑"
//     case .slideDown:                        return "slide ↓"
//     case .tonePortamento:                   return "porta →"
//     case .vibrato:                          return "vibrato"
//     case .tonePortamentoVolumeSlide:        return "porta+vol"
//     case .vibratoVolumeSlide:               return "vib+vol"
//     case .tremolo:                          return "tremolo"
//     case .setPanning(let v):                return "pan \(v)"
//     case .sampleOffset:                     return "offset"
//     case .volumeSlide:                      return "vol slide"
//     case .positionJump(let o):              return "jump \(o)"
//     case .setVolume(let v):                 return "vol \(v)"
//     case .patternBreak(let r):              return "break \(r)"
//     case .setSpeed(let s):                  return "speed \(s)"
//     case .setTempo(let b):                  return "BPM \(b)"
//     case .setFilter:                        return "filter"
//     case .fineSlideUp:                      return "fine ↑"
//     case .fineSlideDown:                    return "fine ↓"
//     case .glissandoControl:                 return "glissando"
//     case .setVibratoWaveform:               return "vib wave"
//     case .setFinetune:                      return "finetune"
//     case .patternLoop:                      return "loop"
//     case .setTremoloWaveform:               return "trem wave"
//     case .retrigNote:                       return "retrig"
//     case .fineVolumeSlideUp:                return "fine vol ↑"
//     case .fineVolumeSlideDown:              return "fine vol ↓"
//     case .noteCut:                          return "cut"
//     case .noteDelay:                        return "delay"
//     case .patternDelay:                     return "row delay"
//     case .setGlobalVolume(let v):           return "gvol \(v)"
//     case .globalVolumeSlide:               return "gvol slide"
//     case .panningSlide:                     return "pan slide"
//     case .retrigVolumeSlide:                return "retrig+vol"
//     case .tremor:                           return "tremor"
//     case .setChannelVolume(let v):          return "ch vol \(v)"
//     case .channelVolumeSlide:               return "ch vol sl"
//     case .extraFinePortaUp:                 return "xfine ↑"
//     case .extraFinePortaDown:               return "xfine ↓"
//     case .panbrello:                        return "panbrello"
//     case .setEnvelopePosition:              return "env pos"
//     case .setFilterCutoff(let v):           return "cut \(v)"
//     case .setFilterResonance(let v):        return "res \(v)"
//     }
// }
