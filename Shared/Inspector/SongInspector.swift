import OpenMPTKit
import SwiftUI

/// Details of the loaded song: its samples and instruments (lit while they
/// sound), the message its author left, and format facts.
struct SongInspector: View {
    /// Wider than this, samples are in two columns.
    private nonisolated static let twoColumnWidth: CGFloat = 240

    let session: PlayerSession

    @AppStorage(VisualsPreference.sampleSpectrogramsKey) private var showsSpectrograms = true
    @State private var sampleColumnCount = 1
    @State private var samplePictures: [Int: SamplePicture] = [:]

    var body: some View {
        if let info = session.info {
            List {
                if !info.instrumentNames.isEmpty {
                    Section("Instruments") {
                        NameList(names: info.instrumentNames, active: session.activeInstruments)
                    }
                }
                Section("Samples") {
                    SampleList(
                        names: info.sampleNames,
                        pictures: showsSpectrograms ? samplePictures : [:],
                        columnCount: sampleColumnCount,
                        session: session
                    )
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
            .onGeometryChange(for: Int.self) { geometry in
                geometry.size.width > Self.twoColumnWidth ? 2 : 1
            } action: { count in
                sampleColumnCount = count
            }
            .task(id: ObjectIdentifier(info)) {
                samplePictures = [:]
                let pictures = await SamplePicture.all(in: info)
                if !Task.isCancelled {
                    samplePictures = pictures
                }
            }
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
            NameRow(number: index + 1, name: name, isActive: active.contains(index + 1))
        }
    }
}

/// Names, with a picture under each sample that has a waveform. With
/// several columns, numbers run down the first, then the next.
private struct SampleList: View {
    let names: [String]
    /// By 1-based sample number.
    let pictures: [Int: SamplePicture]
    let columnCount: Int
    let session: PlayerSession

    var body: some View {
        // Side by side in one list row, so the list still builds only the
        // rows on screen.
        let rowCount = (names.count + columnCount - 1) / columnCount
        ForEach(0..<rowCount, id: \.self) { row in
            HStack(alignment: .top, spacing: 12) {
                ForEach(0..<columnCount, id: \.self) { column in
                    cell(at: row + column * rowCount)
                }
            }
        }
    }

    /// Past the last sample, an empty space that keeps the columns even.
    private func cell(at index: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if names.indices.contains(index) {
                let number = index + 1
                let isActive = session.activeSamples.contains(number)
                NameRow(number: number, name: names[index], isActive: isActive)
                if let picture = pictures[number] {
                    SampleStrip(sample: number, picture: picture, isActive: isActive, session: session)
                        .frame(height: SampleStrip.height)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NameRow: View {
    /// 1-based.
    let number: Int
    let name: String
    let isActive: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(String(format: "%02X", number))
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
