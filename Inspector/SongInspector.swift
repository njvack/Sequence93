import OpenMPTKit
import SwiftUI

/// Details of the loaded song: its samples and instruments (lit while they
/// sound), the message its author left, and format facts.
struct SongInspector: View {
    let session: PlayerSession

    var body: some View {
        if let info = session.info {
            List {
                if !info.instrumentNames.isEmpty {
                    Section("Instruments") {
                        NameList(names: info.instrumentNames, active: session.activeInstruments)
                    }
                }
                Section("Samples") {
                    NameList(names: info.sampleNames, active: session.activeSamples)
                }
                // For formats without a message, libopenmpt returns the sample
                // names, which are already listed.
                if !info.message.isEmpty, !isNameList(info) {
                    Section("Message") {
                        Text(info.message)
                            .font(Typography.sampleName)
                            .textSelection(.enabled)
                    }
                }
                Section("Song") {
                    SongFacts(info: info)
                }
            }
            .listStyle(.sidebar)
        } else {
            ContentUnavailableView("No Song", systemImage: "info.circle")
        }
    }

    private func isNameList(_ info: ModuleInfo) -> Bool {
        let lines = Set(info.message.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) })
        let names = Set((info.sampleNames + info.instrumentNames).map { $0.trimmingCharacters(in: .whitespaces) })
        return lines.subtracting(names).subtracting([""]).isEmpty
    }
}

/// Numbered names. Authors used these as a place to write notes, so blank
/// ones keep their place.
private struct NameList: View {
    let names: [String]
    /// 1-based.
    let active: Set<Int>

    var body: some View {
        ForEach(Array(names.enumerated()), id: \.offset) { index, name in
            let isActive = active.contains(index + 1)
            HStack(spacing: 8) {
                Text(String(format: "%02X", index + 1))
                    .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                Text(name)
                    .foregroundStyle(isActive ? .primary : .secondary)
                    .lineLimit(1)
                    .help(name)
            }
            .font(Typography.sampleName)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct SongFacts: View {
    let info: ModuleInfo

    var body: some View {
        if !info.artist.isEmpty {
            LabeledContent("Artist", value: info.artist)
        }
        LabeledContent("Format", value: info.typeLong)
        if !info.tracker.isEmpty {
            LabeledContent("Tracker", value: info.tracker)
        }
        if !info.date.isEmpty {
            LabeledContent("Date", value: info.date)
        }
        LabeledContent("Channels", value: info.numChannels, format: .number)
        LabeledContent("Patterns", value: info.numPatterns, format: .number)
        LabeledContent("Orders", value: info.orders.count, format: .number)
    }
}
