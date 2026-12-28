import SwiftUI

/// Which moving pictures to show, saved for the whole app. All on by default.
enum VisualsPreference {
    static let channelScopesKey = "showsChannelScopes"
    static let levelMetersKey = "showsLevelMeters"
    static let sampleSpectrogramsKey = "showsSampleSpectrograms"
}

/// Turns each kind of visual on or off, in the toolbar and the View menu.
struct VisualsMenu: View {
    @AppStorage(VisualsPreference.channelScopesKey) private var showsScopes = true
    @AppStorage(VisualsPreference.levelMetersKey) private var showsMeters = true
    @AppStorage(VisualsPreference.sampleSpectrogramsKey) private var showsSpectrograms = true

    var body: some View {
        Menu("Visuals", systemImage: "waveform") {
            Toggle("Channel Scopes", isOn: $showsScopes)
            Toggle("Level Meters", isOn: $showsMeters)
            Toggle("Sample Spectrograms", isOn: $showsSpectrograms)
        }
    }
}
