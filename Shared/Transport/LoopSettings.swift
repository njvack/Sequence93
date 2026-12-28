import OpenMPTKit

/// What the user wants at a song's loop point. There's a default for every
/// song that loops, and any song can have its own.
nonisolated struct LoopSettings: Codable, Hashable {
    var loopsForever = false
    /// Times to play the looping section again. Kept while `loopsForever` is
    /// on, so turning that off brings it back.
    var repeats = 1
    /// Length of the fade after the last repeat. Zero stops at the loop point.
    var fadeSeconds = 8.0

    static let repeatsRange = 0...99
    static let fadeRange = 0.0...30.0

    var looping: Looping {
        loopsForever ? .forever : .repeats(repeats, fadeOut: fadeSeconds)
    }
}
