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
    private(set) var lastInstrumentPerChannel: [Int?] = []

    var currentNotes: [Note]? {
        guard let module = currentModule,
              patternIndex < module.patterns.count,
              rowIndex < module.patterns[patternIndex].rowCount
        else { return nil }
        return module.patterns[patternIndex].rows[rowIndex]
    }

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
                let patIdx = self.renderer?.module.patternOrder[order] ?? 0
                self.patternIndex = patIdx
                if let module = self.currentModule,
                   patIdx < module.patterns.count,
                   row < module.patterns[patIdx].rowCount {
                    for (ch, note) in module.patterns[patIdx].rows[row].enumerated() {
                        if ch < self.lastInstrumentPerChannel.count, let inst = note.instrument {
                            self.lastInstrumentPerChannel[ch] = inst
                        }
                    }
                }
            }
        }
        isPlaying = false
        audioEngine.setRenderer(newRenderer)
        renderer = newRenderer
        currentModule = module
        orderIndex = 0
        rowIndex = 0
        patternIndex = 0
        lastInstrumentPerChannel = Array(repeating: nil, count: module.channelCount)
        let firstPatIdx = module.patternOrder.first ?? 0
        if firstPatIdx < module.patterns.count, !module.patterns[firstPatIdx].rows.isEmpty {
            for (ch, note) in module.patterns[firstPatIdx].rows[0].enumerated() {
                if let inst = note.instrument {
                    lastInstrumentPerChannel[ch] = inst
                }
            }
        }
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
