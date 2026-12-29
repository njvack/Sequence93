import OpenMPTKit
import Testing
@testable import Sequence93

private func cell(note: PatternCell.Note? = nil, volume: Effect? = nil, effect: Effect? = nil) -> PatternCell {
    PatternCell(note: note, instrument: nil, volumeEffect: volume, effect: effect)
}

@MainActor
struct EffectReadoutTests {
    @Test func labelsSayWhatEffectsDo() {
        #expect(Effect.portamentoUp(speed: 3).label == "slide ↑ 3")
        #expect(Effect.vibrato(speed: 4, depth: 2).label == "vibrato 4/2")
        #expect(Effect.volumeSlide(.down(4)).label == "volume ↓ 4")
        #expect(Effect.setPanning(128).label == "pan center")
        #expect(Effect.setPanning(0).label == "pan L 100")
        #expect(Effect.setPanning(192).label == "pan R 50")
    }

    @Test func repeatedValuesAreLeftOut() {
        #expect(Effect.tonePortamento(speed: 0).label == "glide")
        #expect(Effect.vibrato(speed: 0, depth: 0).label == "vibrato")
        #expect(Effect.volumeSlide(.repeatLast).label == "volume slide")
    }

    @Test func effectsThatDoNothingHaveNoLabel() {
        #expect(Effect.volumeSlide(.nothing).label == nil)
        #expect(Effect.other.label == nil)
        #expect(Effect.tonePortamentoAndVolumeSlide(.nothing).label == "glide")
    }

    @Test func effectOnThePlayingRowIsCurrent() throws {
        let readout = try #require(EffectReadout(row: 0) { _ in cell(note: .on(61), effect: .setSpeed(ticksPerRow: 6)) })
        #expect(readout.text == "speed 6")
        #expect(readout.isCurrent)
    }

    @Test func effectStaysUntilTheNextNote() throws {
        let rows = [
            cell(note: .on(61), effect: .portamentoUp(speed: 1)), cell(), cell(), cell(note: .on(64)), cell(),
        ]
        let held = try #require(EffectReadout(row: 2) { rows[$0] })
        #expect(held.text == "slide ↑ 1")
        #expect(!held.isCurrent)
        #expect(EffectReadout(row: 3) { rows[$0] } == nil)
        #expect(EffectReadout(row: 4) { rows[$0] } == nil)
    }

    @Test func volumeColumnShowsEffectsButNotPlainVolumes() {
        #expect(EffectReadout(row: 0) { _ in cell(volume: .setVolume(40)) } == nil)
        #expect(EffectReadout(row: 0) { _ in cell(volume: .volumeSlide(.up(2))) }?.text == "volume ↑ 2")
    }
}
