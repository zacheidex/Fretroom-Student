import Accelerate
import Foundation

nonisolated struct SignalFrame: Sendable {
    let time: Double
    let level: Double
    let frequency: Double?
    let attack: Pluck?
}

/// One instance lives on a serial analysis queue. Input timestamps come from the sample count.
nonisolated final class PitchTracker {
    private let decimation: Int
    private let rate: Double
    private let window = 640
    private let hop = 128
    private var samples: [Float] = []
    private var partial: Float = 0
    private var partialCount = 0
    private var processed = 0
    private var previousLevel = 0.0
    private var floorLevel = 0.00025
    private var pendingAttack: Double?
    private var lastAttack = -10.0
    private var lastNote: Int?
    private var candidate: Int?
    private var stableFrames = 0
    private var quietFrames = 0

    init(sampleRate: Double) {
        decimation = max(1, Int((sampleRate / 12_000).rounded()))
        rate = sampleRate / Double(decimation)
        samples.reserveCapacity(2048)
    }

    func consume(_ input: [Float]) -> [SignalFrame] {
        for value in input {
            partial += value
            partialCount += 1
            if partialCount == decimation {
                samples.append(partial / Float(decimation))
                partial = 0
                partialCount = 0
            }
        }
        var frames: [SignalFrame] = []
        var offset = 0
        while samples.count - offset >= window {
            let frame = samples.withUnsafeBufferPointer { buffer in
                analyze(buffer.baseAddress! + offset, time: Double(processed) / rate)
            }
            frames.append(frame)
            offset += hop
            processed += hop
        }
        if offset > 0 { samples.removeFirst(offset) }
        return frames
    }

    private func analyze(_ x: UnsafePointer<Float>, time: Double) -> SignalFrame {
        var power: Float = 0
        vDSP_rmsqv(x + window - hop, 1, &power, vDSP_Length(hop))
        let level = Double(power)
        let gate = max(0.0011, min(0.012, floorLevel * 3.0))
        let end = time + Double(window) / rate
        if level < gate {
            floorLevel = 0.97 * floorLevel + 0.03 * level
            quietFrames += 1
            if quietFrames >= 4 { lastNote = nil; candidate = nil; stableFrames = 0; pendingAttack = nil }
        } else {
            if pendingAttack == nil, level > max(gate * 1.4, previousLevel * 1.65), end - lastAttack > 0.09 {
                pendingAttack = max(0, end - Double(hop) / rate)
            }
            quietFrames = 0
        }
        previousLevel = max(level, previousLevel * 0.71)

        let frequency = level >= gate ? estimate(x) : nil
        var attack: Pluck?
        if let frequency {
            let pitch = Guitar.midi(frequency)
            let note = Int(pitch.rounded())
            if candidate == note { stableFrames += 1 } else { candidate = note; stableFrames = 1 }
            if let mark = pendingAttack, end - mark > 0.12 { pendingAttack = nil }
            let changed = note != lastNote
            // The level sees a new attack before the longer pitch window sees the new note.
            // Wait for a post-attack window so a string change cannot re-trigger the old pitch.
            let settled = pendingAttack.map { end - $0 >= Double(window) / rate } ?? true
            if settled, stableFrames >= 3, end - lastAttack > 0.095, changed || pendingAttack != nil {
                let onset = pendingAttack ?? max(0, end - Double(window / 2 + hop) / rate)
                attack = Pluck(pitch: pitch, time: max(0, onset), level: level)
                pendingAttack = nil
                lastAttack = onset
                lastNote = note
            }
        } else {
            stableFrames = 0
            candidate = nil
        }
        return SignalFrame(time: end, level: level, frequency: frequency, attack: attack)
    }

    // YIN cumulative mean normalized difference, followed by parabolic lag refinement.
    private func estimate(_ x: UnsafePointer<Float>) -> Double? {
        let upper = min(window / 2, Int(rate / 66))
        let lower = max(2, Int(rate / 1400))
        guard upper > lower + 2 else { return nil }
        let count = vDSP_Length(window - upper)
        var previous: Float = 1
        var beforePrevious: Float = 1
        var sum: Float = 0
        for lag in 1...upper {
            var difference: Float = 0
            vDSP_distancesq(x, 1, x + lag, 1, &difference, count)
            sum += difference
            let normalized = sum > 0 ? difference * Float(lag) / sum : 1
            if lag > lower, previous < 0.10, previous <= beforePrevious, previous < normalized {
                let curve = beforePrevious - 2 * previous + normalized
                let delta = curve > 0 ? 0.5 * (beforePrevious - normalized) / curve : 0
                let refined = Double(lag - 1) + Double(min(0.5, max(-0.5, delta)))
                return rate / refined
            }
            beforePrevious = previous
            previous = normalized
        }
        return nil
    }
}
