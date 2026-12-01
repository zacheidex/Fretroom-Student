import AVFoundation
import CryptoKit
import Foundation

/// Only a teacher's explicit demonstration capture owns this buffer. Student inputs go straight to the pitch tracker.
nonisolated final class DemoRecording: @unchecked Sendable {
    private static let sampleRate = 24_000
    static let maxBytes = 512 * 1024
    private let lock = NSLock()
    private var samples: [Float] = []
    private var phase = 0.0
    private var sum: Float = 0
    private var count = 0

    func append(_ block: [Float], rate: Double) {
        guard rate >= 8_000 && rate.isFinite else { return }
        lock.withLock {
            let capacity = Self.sampleRate * 60
            for value in block {
                if samples.count >= capacity { return }
                sum += value
                count += 1
                phase += Double(Self.sampleRate)
                if phase >= rate {
                    let averaged = sum / Float(count)
                    while phase >= rate && samples.count < capacity { samples.append(averaged); phase -= rate }
                    sum = 0
                    count = 0
                }
            }
        }
    }

    func encoded(from start: Double, until end: Double?) throws -> Data {
        let slice = lock.withLock {
            let rate = Double(Self.sampleRate)
            let first = min(samples.count, max(0, Int((start * rate).rounded())))
            let last = end.map { min(samples.count, max(first, Int(($0 * rate).rounded()))) } ?? samples.count
            return Array(samples[first..<last])
        }
        let rate = Double(Self.sampleRate)
        guard !slice.isEmpty, let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(slice.count)),
              let channel = buffer.floatChannelData?[0] else { throw CocoaError(.fileReadCorruptFile) }
        buffer.frameLength = buffer.frameCapacity
        slice.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: slice.count) }
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        try autoreleasepool {
            let file = try AVAudioFile(forWriting: url, settings: [AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000],
                commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
        }
        let data = try Data(contentsOf: url)
        guard data.count <= Self.maxBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        return data
    }

    static func id(for data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
    static func validID(_ id: String) -> Bool {
        id.utf8.count == 64 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
    static func matches(id: String, data: Data) -> Bool {
        validID(id) && (16...maxBytes).contains(data.count) && data[4..<8].elementsEqual("ftyp".utf8) && Self.id(for: data) == id
    }
    static func isPlayable(_ data: Data) -> Bool {
        guard let probe = try? AVAudioPlayer(data: data) else { return false }
        return probe.duration > 0 && probe.duration <= 61 && probe.numberOfChannels == 1
    }
}
