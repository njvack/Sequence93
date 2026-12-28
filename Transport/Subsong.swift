import Foundation

/// One of the separate pieces of music in a module file. Most files have one.
nonisolated struct Subsong: Identifiable, Hashable {
    /// 0-based, as OpenMPTKit counts them. The first is the main song.
    let index: Int
    /// The composer's name for it, if there is one.
    let name: String?
    /// Length of one time through, or nil if that can't be worked out.
    let durationSeconds: Double?

    init(index: Int, name: String, durationSeconds: Double?) {
        self.index = index
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.name = trimmed.isEmpty ? nil : trimmed
        self.durationSeconds = durationSeconds.flatMap { $0.isFinite ? $0 : nil }
    }

    var id: Int { index }

    var title: String { name ?? String(localized: "Subsong \(index + 1)") }
}
