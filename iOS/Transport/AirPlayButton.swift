import AVKit
import SwiftUI

/// Opens the system's list of AirPlay speakers and other audio outputs.
struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .label
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
