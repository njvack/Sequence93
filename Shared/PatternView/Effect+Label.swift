import OpenMPTKit

nonisolated extension Effect {
    /// What the effect does, in a few words. Values that repeat an earlier
    /// one (written as 0) are left out. `nil` if it does nothing by itself.
    var label: String? {
        switch self {
        case .arpeggio(let first, let second): "arpeggio \(first)/\(second)"
        case .portamentoUp(let speed): Self.label("slide ↑", speed)
        case .portamentoDown(let speed): Self.label("slide ↓", speed)
        case .finePortamentoUp(let speed): Self.label("fine slide ↑", speed)
        case .finePortamentoDown(let speed): Self.label("fine slide ↓", speed)
        case .extraFinePortamentoUp(let speed): Self.label("x-fine slide ↑", speed)
        case .extraFinePortamentoDown(let speed): Self.label("x-fine slide ↓", speed)
        case .tonePortamento(let speed): Self.label("glide", speed)
        case .vibrato(let speed, let depth): Self.label("vibrato", speed, depth)
        case .fineVibrato(let speed, let depth): Self.label("fine vibrato", speed, depth)
        case .setGlissando(let isOn): Self.label("glissando", isOn: isOn)
        case .setFinetune(let eighths): "finetune \(Self.signed(eighths))"

        case .setVolume(let volume): "volume \(volume)"
        case .volumeSlide(let slide): Self.label("volume", slide)
        case .tonePortamentoAndVolumeSlide(let slide): Self.label("glide + vol", slide) ?? "glide"
        case .vibratoAndVolumeSlide(let slide): Self.label("vibrato + vol", slide) ?? "vibrato"
        case .tremolo(let speed, let depth): Self.label("tremolo", speed, depth)
        case .tremor(let on, let off): Self.label("tremor", on, off)
        case .setChannelVolume(let volume): "chan vol \(volume)"
        case .channelVolumeSlide(let slide): Self.label("chan vol", slide)
        case .setGlobalVolume(let volume): "global vol \(volume)"
        case .globalVolumeSlide(let slide): Self.label("global vol", slide)

        case .setPanning(let panning): Self.panningLabel(panning)
        case .panningSlide(let slide): Self.label(slide)
        case .panbrello(let speed, let depth): Self.label("panbrello", speed, depth)
        case .setSurround(let isOn): Self.label("surround", isOn: isOn)

        case .sampleOffset(let frames): Self.label("offset", frames)
        case .highSampleOffset(let frames): Self.label("offset +", frames)
        case .retrigger(let interval, _): Self.label("retrigger", interval)
        case .cutNote(let tick): "cut at \(tick)"
        case .delayNote(let tick): "delay \(tick)"
        case .releaseNote(let tick): "release at \(tick)"
        case .setEnvelopePosition(let tick): "envelope at \(tick)"
        case .setPlayDirection(let isBackwards): isBackwards ? "backwards" : "forwards"
        case .endBackgroundNotes: "end old notes"
        case .setNewNoteAction: "new note action"
        case .setEnvelope(_, let isEnabled): Self.label("envelope", isOn: isEnabled)
        case .invertLoop(let speed): Self.label("invert loop", speed)

        case .setVibratoWaveform: "vibrato wave"
        case .setTremoloWaveform: "tremolo wave"
        case .setPanbrelloWaveform: "panbrello wave"

        case .setSpeed(let ticksPerRow): "speed \(ticksPerRow)"
        case .setTempo(let tempo): "tempo \(tempo)"
        case .tempoSlide(let amount): amount == 0 ? "tempo slide" : "tempo \(Self.signed(amount))"
        case .jump(let order): "jump to \(order)"
        case .breakPattern(let row): "break to \(row)"
        case .setPatternLoopStart: "loop start"
        case .loopPattern(let count): "loop ×\(count)"
        case .delayPattern(let rows): "hold \(rows) rows"
        case .extendRow(let ticks): "hold \(ticks) ticks"

        case .setAmigaFilter(let isOn): Self.label("filter", isOn: isOn)
        case .selectMacro(let macro): "macro \(macro)"
        case .macro(let parameter, let isSmooth): isSmooth ? "macro → \(parameter)" : "macro = \(parameter)"

        case .parameterExtension, .other: nil
        }
    }
}

// MARK: - Private

private nonisolated extension Effect {
    static func label(_ name: String, _ value: Int) -> String {
        value == 0 ? name : "\(name) \(value)"
    }

    static func label(_ name: String, _ first: Int, _ second: Int) -> String {
        first == 0 && second == 0 ? name : "\(name) \(first)/\(second)"
    }

    static func label(_ name: String, isOn: Bool) -> String {
        "\(name) \(isOn ? "on" : "off")"
    }

    static func label(_ name: String, _ slide: VolumeSlide) -> String? {
        switch slide {
        case .up(let amount), .fineUp(let amount): label("\(name) ↑", amount)
        case .down(let amount), .fineDown(let amount): label("\(name) ↓", amount)
        case .repeatLast: "\(name) slide"
        case .nothing: nil
        }
    }

    static func label(_ slide: PanningSlide) -> String? {
        switch slide {
        case .left(let amount), .fineLeft(let amount): label("pan ←", amount)
        case .right(let amount), .fineRight(let amount): label("pan →", amount)
        case .repeatLast: "pan slide"
        case .nothing: nil
        }
    }

    /// Percent of the way from the center (128) to one side.
    static func panningLabel(_ panning: Int) -> String {
        let percent = (Double(abs(panning - 128)) / 128 * 100).rounded()
        if percent == 0 {
            return "pan center"
        }
        return "pan \(panning < 128 ? "L" : "R") \(Int(percent))"
    }

    static func signed(_ value: Int) -> String {
        value > 0 ? "+\(value)" : "\(value)"
    }
}
