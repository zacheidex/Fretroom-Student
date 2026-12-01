import Accelerate
import Foundation

nonisolated enum OpenChord: String, CaseIterable, Codable, Identifiable, Sendable {
    case C, G, D, Am, Em, A, E, Dm
    var id: Self { self }
    // Low E to high E. A negative fret marks a muted string.
    var frets: [Int] {
        switch self {
        case .C: [-1, 3, 2, 0, 1, 0]
        case .G: [3, 2, 0, 0, 0, 3]
        case .D: [-1, -1, 0, 2, 3, 2]
        case .Dm: [-1, -1, 0, 2, 3, 1]
        case .E: [0, 2, 2, 1, 0, 0]
        case .Em: [0, 2, 2, 0, 0, 0]
        case .A: [-1, 0, 2, 2, 2, 0]
        case .Am: [-1, 0, 2, 2, 1, 0]
        }
    }
    var pitches: [Int] { zip(Guitar.strings, frets).compactMap { string, fret in fret < 0 ? nil : string + fret } }
}

struct ChordAttempt: Codable, Hashable {
    let target: OpenChord
    let heard: OpenChord
}
struct ChordPractice: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    let attempts: [ChordAttempt]
    var courseID: String? = nil
    var correct: Int { attempts.filter { $0.target == $0.heard }.count }
}

nonisolated struct ChordFrame: Sendable {
    let chord: OpenChord?
    let level: Float
}

/// Matches common open-position guitar voicings. Frames without distinct chord-tone evidence stay unclassified.
nonisolated final class ChordDetector {
    private let hop = 512
    private let size = 3072
    private let lowest = 37
    private let highest = 84
    private let decimation: Int
    private var cosine: [[Float]] = []
    private var sine: [[Float]] = []
    private var buffer: [Float] = []
    private var partial: Float = 0
    private var count = 0
    private var candidate: OpenChord?
    private var stable = 0

    init(sampleRate: Double) {
        decimation = max(1, Int((sampleRate / 12_000).rounded()))
        let rate = sampleRate / Double(decimation)
        let window = (0..<size).map { 0.5 - 0.5 * cos(2 * .pi * Double($0) / Double(size - 1)) }
        for midi in lowest...highest {
            let omega = 2 * Double.pi * Guitar.frequency(Double(midi)) / rate
            cosine.append(window.enumerated().map { Float($0.element * cos(omega * Double($0.offset))) })
            sine.append(window.enumerated().map { Float($0.element * sin(omega * Double($0.offset))) })
        }
    }

    func consume(_ input: [Float]) -> [ChordFrame] {
        for sample in input {
            partial += sample
            count += 1
            if count == decimation { buffer.append(partial / Float(decimation)); partial = 0; count = 0 }
        }
        var offset = 0
        var results: [ChordFrame] = []
        while buffer.count - offset >= size {
            results.append(buffer.withUnsafeBufferPointer { analyze($0.baseAddress! + offset) })
            offset += hop
        }
        if offset > 0 { buffer.removeFirst(offset) }
        return results
    }

    private func analyze(_ x: UnsafePointer<Float>) -> ChordFrame {
        var level: Float = 0
        vDSP_rmsqv(x, 1, &level, vDSP_Length(size))
        let guess = level >= 0.002 ? identify(x) : nil
        if guess != nil && candidate == guess { stable += 1 } else { candidate = guess; stable = 1 }
        return ChordFrame(chord: stable >= 2 ? guess : nil, level: level)
    }

    private func identify(_ x: UnsafePointer<Float>) -> OpenChord? {
        var spectrum = [Float](repeating: 0, count: highest + 2)
        for midi in lowest...highest {
            let i = midi - lowest
            var re: Float = 0, im: Float = 0
            vDSP_dotpr(x, 1, cosine[i], 1, &re, vDSP_Length(size))
            vDSP_dotpr(x, 1, sine[i], 1, &im, vDSP_Length(size))
            spectrum[midi] = hypot(re, im)
        }
        var energy = [Float](repeating: 0, count: spectrum.count)
        for p in 40...highest {
            let shoulders = (spectrum[p - 1] + spectrum[p + 1]) * 0.46
            let overtones = spectrum[p - 12] * 0.43 + spectrum[p - 19] * 0.22 + spectrum[p - 24] * 0.12 + spectrum[p - 28] * 0.09
            energy[p] = max(0, spectrum[p] - max(shoulders, overtones))
        }
        let peak = energy.max() ?? 0
        guard peak > 0 else { return nil }
        let norm = sqrt(energy.reduce(0) { $0 + $1 * $1 })
        let ranked = OpenChord.allCases.map { chord -> (OpenChord, Float, Float) in
            let pitches = chord.pitches
            var classes: [Int: Float] = [:]
            var dot: Float = 0
            for p in pitches {
                dot += energy[p]
                classes[p % 12] = max(classes[p % 12] ?? 0, energy[p])
            }
            let fit = dot / (sqrt(Float(pitches.count)) * norm)
            return (chord, fit, (classes.values.min() ?? 0) / peak)
        }.sorted { $0.1 > $1.1 }
        let best = ranked[0]
        guard best.1 >= 0.68, best.2 >= 0.12, best.1 - ranked[1].1 > 0.042 else { return nil }
        return best.0
    }
}
