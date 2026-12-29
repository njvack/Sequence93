nonisolated enum RepeatMode: String, CaseIterable {
    case off
    case all
    case one

    /// The mode after this one when a button cycles through them.
    var next: RepeatMode {
        switch self {
        case .off: .all
        case .all: .one
        case .one: .off
        }
    }
}
