/// How wide a song's stereo is, in percent: 0 is mono and 100 is as written.
/// Many older songs put each channel all the way to one side, which is tiring
/// on headphones.
enum StereoSeparation {
    /// The default until the user picks one.
    static let standard = 75
    static let range = 0...100
    /// The slider moves in steps of this size.
    static let step = 5
}
