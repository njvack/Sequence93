import Foundation
import Observation
import SwiftModCore
import SwiftModFormats
import SwiftModEngine

@Observable
final class PlayerSession {
    var currentModule: Module?
    var isPlaying = false

    private(set) var orderIndex: Int = 0
    private(set) var rowIndex: Int = 0
    private(set) var patternIndex: Int = 0

    @ObservationIgnored private var renderer: ModuleRenderer?
    @ObservationIgnored private let audioEngine = AudioEngine()

    func load(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        let module = try MODLoader.load(data)
        let newRenderer = ModuleRenderer(module: module, sampleRate: Int(AudioEngine.sampleRate))
        newRenderer.onRow = { [weak self] order, row in
            DispatchQueue.main.async {
                guard let self else { return }
                self.orderIndex = order
                self.rowIndex = row
                self.patternIndex = self.renderer?.module.patternOrder[order] ?? 0
            }
        }
        isPlaying = false
        audioEngine.setRenderer(newRenderer)
        renderer = newRenderer
        currentModule = module
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }

    func play() {
        guard currentModule != nil else { return }
        audioEngine.isPlaying = true
        isPlaying = true
    }

    func pause() {
        audioEngine.isPlaying = false
        isPlaying = false
    }

    func stop() {
        audioEngine.isPlaying = false
        isPlaying = false
        renderer?.seek(toOrder: 0, row: 0)
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
    }
}
