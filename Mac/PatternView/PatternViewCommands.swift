import SwiftUI

/// View menu items for the pattern display: layout choice, visuals and
/// timeline zoom.
struct PatternViewCommands: Commands {
    @AppStorage(PatternLayoutPreference.storageKey) private var preference = PatternLayoutPreference.automatic
    @AppStorage(TimelineLayout.zoomStorageKey) private var zoom = TimelineLayout.defaultZoom
    @FocusedValue(\.showsPatternTimeline) private var showsTimeline

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            Picker("Pattern Layout", selection: $preference) {
                Text("Automatic").tag(PatternLayoutPreference.automatic)
                Text("Tracker").tag(PatternLayoutPreference.tracker)
                Text("Timeline").tag(PatternLayoutPreference.timeline)
            }
            VisualsMenu()
            Button("Zoom In") {
                zoom = TimelineLayout.zoomedIn(from: zoom)
            }
            .keyboardShortcut("=", modifiers: .command)
            .disabled(showsTimeline != true || zoom >= TimelineLayout.zoomRange.upperBound)
            Button("Zoom Out") {
                zoom = TimelineLayout.zoomedOut(from: zoom)
            }
            .keyboardShortcut("-", modifiers: .command)
            .disabled(showsTimeline != true || zoom <= TimelineLayout.zoomRange.lowerBound)
            Button("Actual Size") {
                zoom = TimelineLayout.defaultZoom
            }
            .keyboardShortcut("0", modifiers: .command)
            .disabled(showsTimeline != true || zoom == TimelineLayout.defaultZoom)
            Divider()
        }
    }
}
