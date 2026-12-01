import Accelerate
import AVFoundation
import Foundation
import Observation

nonisolated enum SoundPlan: Sendable {
    case phrase([Pluck])
    case phraseLoop([Pluck], period: Double)
    case strum(OpenChord)
    case reference(Int)
    case clicks(bpm: Int, beats: Int)

    var loops: Bool {
        if case .phraseLoop = self { return true }
        if case .clicks = self { return true }
        return false
    }
}

nonisolated enum SoundMaker {
    static let rate = 22_050

    // Six two-second, mono samples in standard string order, prepared at our output rate.
    private static let recordedStrings: [Float]? = {
        guard let url = Bundle.main.url(forResource: "SteelStrings", withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              file.processingFormat.sampleRate == Double(rate), file.length == rate * 2 * Guitar.strings.count,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil, let data = buffer.floatChannelData else { return nil }
        return Array(UnsafeBufferPointer(start: data[0], count: Int(buffer.frameLength)))
    }()

    static func wave(_ plan: SoundPlan) -> Data {
        let hits: [Pluck]
        let duration: Double
        let recordings: [Float]?
        let click: Bool
        if case .clicks = plan { click = true } else { click = false }
        let strum: Bool
        if case .strum = plan { strum = true } else { strum = false }
        switch plan {
        case let .phraseLoop(events, period):
            hits = events
            recordings = recordedStrings
            duration = max(0.2, period)
        case let .strum(chord):
            hits = chord.pitches.enumerated().map { Pluck(pitch: Double($0.element), time: Double($0.offset) * 0.022) }
            recordings = recordedStrings
            duration = 1.25
        case let .phrase(events):
            hits = events
            recordings = recordedStrings
            duration = max(0.2, (events.last?.time ?? 0) + 0.95)
        case let .reference(midi):
            hits = [Pluck(pitch: Double(midi), time: 0)]
            duration = 1
            recordings = nil
        case let .clicks(bpm, beats):
            recordings = nil
            let beat = 60 / Double(bpm)
            hits = (0..<beats).map { Pluck(pitch: $0 == 0 ? 89 : 81, time: Double($0) * beat) }
            duration = Double(beats) * beat
        }
        var pcm = [Int16](repeating: 0, count: max(1, Int((duration * Double(rate)).rounded())))
        let levels = hits.compactMap(\.level).filter { $0 > 0 }.sorted()
        let median = levels.isEmpty ? 1 : levels[levels.count / 2]
        let loudest = levels.last ?? 1
        for (i, hit) in hits.enumerated() {
            // One gain for the whole phrase preserves the teacher's relative accents without clipping loud notes.
            let gain = strum ? 0.42 : (hit.level ?? median) / loudest
            let start = max(0, Int((hit.time * Double(rate)).rounded()))
            guard start < pcm.count else { continue }
            let gap = i + 1 < hits.count ? hits[i + 1].time - hit.time : 1
            let length = min(pcm.count - start, Int((strum ? 1.05 : click ? 0.045 : max(0.06, min(0.92, gap * 0.88))) * Double(rate)))
            let frequency = Guitar.frequency(hit.pitch)
            let root = Guitar.strings.indices.min { abs(Double(Guitar.strings[$0]) - hit.pitch) < abs(Double(Guitar.strings[$1]) - hit.pitch) } ?? 0
            let stride = frequency / Guitar.frequency(Double(Guitar.strings[root]))
            let base = root * rate * 2
            for j in 0..<length {
                let t = Double(j) / Double(rate)
                let phase = 2 * Double.pi * frequency * t
                let value: Double
                if click {
                    value = sin(phase) * exp(-95 * t) * min(1, t * 1300) * 0.67
                } else if let recordings {
                    let offset = min(Double(rate * 2 - 2), Double(j) * stride)
                    let index = Int(offset)
                    let fraction = offset - Double(index)
                    let a = Double(recordings[base + index]), b = Double(recordings[base + index + 1])
                    let fade = min(1, Double(length - j) / (0.025 * Double(rate)))
                    value = (a + (b - a) * fraction) * fade
                } else {
                    let body = sin(phase) + 0.43 * sin(2 * phase) + 0.23 * sin(3 * phase) + 0.10 * sin(5 * phase)
                    let edge = min(1, t * 200, Double(length - j) / (0.025 * Double(rate)))
                    value = 0.46 * body * exp(-3.2 * t) * edge
                }
                pcm[start + j] = Int16(clamping: Int(pcm[start + j]) + Int(value * gain * 32767))
            }
        }
        var data = Data()
        func ascii(_ text: String) { data.append(contentsOf: text.utf8) }
        func number<T: FixedWidthInteger>(_ value: T) {
            var little = value.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        let bytes = UInt32(pcm.count * 2)
        ascii("RIFF"); number(bytes + 36); ascii("WAVEfmt "); number(UInt32(16))
        number(UInt16(1)); number(UInt16(1)); number(UInt32(rate)); number(UInt32(rate * 2))
        number(UInt16(2)); number(UInt16(16)); ascii("data"); number(bytes)
        pcm.withUnsafeBytes { data.append(contentsOf: $0) }
        return data
    }
}

enum AudioIssue {
    case denied, input, output, interrupted, file, empty, tooLong, voice

    func message(_ l: AppLanguage) -> String {
        switch self {
        case .denied: l("Allow microphone access in Settings to hear your guitar.", "请在系统设置中允许使用麦克风，以便听到你的演奏。", "연주를 들을 수 있도록 설정에서 마이크 접근을 허용해 주세요.")
        case .input: l("No microphone is available. Connect an input and try again.", "麦克风不可用。请连接输入设备后重试。", "사용할 수 있는 마이크가 없어요. 입력 장치를 연결한 뒤 다시 시도하세요.")
        case .output: l("Playback is unavailable. Check your audio output and try again.", "暂时无法播放。请检查音频输出后重试。", "재생할 수 없어요. 출력 장치를 확인한 뒤 다시 시도하세요.")
        case .interrupted: l("Audio was interrupted. Start again when you’re ready.", "音频已中断。准备好后可以重新开始。", "오디오가 중단되었어요. 준비되면 다시 시작하세요.")
        case .file: l("This audio file could not be read. Try a WAV, AIFF, or M4A file.", "无法读取音频。请尝试 WAV、AIFF 或 M4A 文件。", "오디오를 읽을 수 없어요. WAV, AIFF 또는 M4A 파일을 선택하세요.")
        case .empty: l("No clear guitar notes were heard. Play one string at a time, closer to the microphone.", "没有听到清晰的吉他单音。请靠近麦克风，每次只弹一根弦。", "또렷한 기타 음이 들리지 않았어요. 마이크 가까이에서 한 번에 한 줄씩 연주하세요.")
        case .voice: l("A voice for this language is unavailable. Add one in your device’s speech settings.", "设备上没有可用的所选语言语音，请在系统朗读设置中添加。", "이 언어의 음성이 없어요. 기기의 음성 설정에서 추가하세요.")
        case .tooLong: l("Choose a recording up to 60 seconds long.", "请选择 60 秒以内的录音。", "60초 이내의 녹음을 선택하세요.")
        }
    }
}

nonisolated enum InputSamples {
    static func mono(_ buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { return [] }
        let count = Int(buffer.frameLength)
        let stride = buffer.stride
        var selected = channels[0]
        // An interface may carry a guitar on a single channel or an out-of-phase stereo pair.
        if buffer.format.channelCount > 1 {
            var loudest: Float = -1
            for i in 0..<Int(buffer.format.channelCount) {
                let channel = buffer.format.isInterleaved ? channels[0] + i : channels[i]
                var level: Float = 0
                vDSP_rmsqv(channel, vDSP_Stride(stride), &level, vDSP_Length(count))
                if level > loudest { loudest = level; selected = channel }
            }
        }
        if stride == 1 { return Array(UnsafeBufferPointer(start: selected, count: count)) }
        return (0..<count).map { selected[$0 * stride] }
    }
}

nonisolated private enum RecordingError: Error { case invalid, long }

nonisolated enum RecordingReader {
    static func read(_ url: URL, demonstration: DemoRecording? = nil) throws -> [Pluck] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard format.sampleRate >= 8000, format.channelCount > 0 else { throw RecordingError.invalid }
        guard Double(file.length) / format.sampleRate <= 60 else { throw RecordingError.long }
        let tracker = PitchTracker(sampleRate: format.sampleRate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else { throw RecordingError.invalid }
        var notes: [Pluck] = []
        while file.framePosition < file.length {
            try Task.checkCancellation()
            try file.read(into: buffer, frameCount: 4096)
            let mono = InputSamples.mono(buffer)
            guard !mono.isEmpty else { break }
            demonstration?.append(mono, rate: format.sampleRate)
            notes.append(contentsOf: tracker.consume(mono).compactMap(\.attack))
        }
        return notes
    }
}

@MainActor @Observable
final class StudioAudio {
    enum Mode: Equatable { case idle, requesting, listening, preparing, playing, analyzing }
    private(set) var mode = Mode.idle
    private(set) var frame: SignalFrame?
    var issue: AudioIssue?
    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var sessionActive = false
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var observer: NSObjectProtocol?
    @ObservationIgnored private var interruption: NSObjectProtocol?
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private let speech = AVSpeechSynthesizer()

    var isInput: Bool { mode == .listening || mode == .requesting }
    var isOutput: Bool { mode == .playing || mode == .preparing }
    var playbackTime: TimeInterval { player?.currentTime ?? 0 }

    func stop() {
        generation = UUID()
        task?.cancel()
        task = nil
        if let observer { NotificationCenter.default.removeObserver(observer); self.observer = nil }
        if let interruption { NotificationCenter.default.removeObserver(interruption); self.interruption = nil }
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            self.engine = nil
        }
        player?.stop()
        player = nil
        speech.stopSpeaking(at: .immediate)
        #if os(iOS) || os(visionOS)
        if sessionActive {
            sessionActive = false
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        #endif
        mode = .idle
        frame = nil
        issue = nil
    }

    func listen(demonstration: DemoRecording? = nil, _ receive: @escaping @MainActor (SignalFrame) -> Void = { _ in }) {
        startInput(chords: nil, demonstration: demonstration, receive: receive)
    }

    func listenForChords(_ chords: @escaping @MainActor (ChordFrame) -> Void) {
        startInput(chords: chords, receive: { _ in })
    }

    private func startInput(chords: (@MainActor (ChordFrame) -> Void)?, demonstration: DemoRecording? = nil, receive: @escaping @MainActor (SignalFrame) -> Void) {
        stop()
        let key = generation
        mode = .requesting
        task = Task { [weak self] in
            #if os(macOS)
            let allowed = await AVCaptureDevice.requestAccess(for: .audio)
            #else
            let allowed = await AVAudioApplication.requestRecordPermission()
            #endif
            guard let self, self.generation == key else { return }
            guard allowed else { self.fail(.denied); return }
            do {
                #if os(iOS) || os(visionOS)
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .measurement, options: [])
                try session.setActive(true)
                self.sessionActive = true
                #endif
                let audioEngine = AVAudioEngine()
                let input = audioEngine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.channelCount > 0, format.sampleRate >= 8000 else { self.fail(.input); return }
                let deliver: @MainActor @Sendable ([SignalFrame]) -> Void = { [weak self] frames in
                    guard let self, self.generation == key, self.mode == .listening else { return }
                    self.frame = frames.last
                    for frame in frames where frame.attack != nil { receive(frame) }
                }
                if let chords {
                    Self.installChordTap(on: input, format: format) { [weak self] frame in
                        guard let self, self.generation == key, self.mode == .listening else { return }
                        chords(frame)
                    }
                } else { Self.installInputTap(on: input, format: format, demonstration: demonstration, deliver: deliver) }

                self.engine = audioEngine
                audioEngine.prepare()
                try audioEngine.start()
                self.mode = .listening
                self.observeChanges(engine: audioEngine, key: key)
            } catch { self.fail(.input) }
        }
    }

    // The tap is created outside actor isolation. Only owned samples leave the audio callback.
    nonisolated static func installInputTap(on input: AVAudioNode, format: AVAudioFormat, demonstration: DemoRecording? = nil,
                                           deliver: @escaping @MainActor @Sendable ([SignalFrame]) -> Void) {
        let tracker = PitchTracker(sampleRate: format.sampleRate)
        let queue = DispatchQueue(label: "fretroom.pitch", qos: .userInitiated)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            let samples = InputSamples.mono(buffer)
            guard !samples.isEmpty else { return }
            queue.async {
                demonstration?.append(samples, rate: format.sampleRate)
                let frames = tracker.consume(samples)
                guard !frames.isEmpty else { return }
                DispatchQueue.main.async { deliver(frames) }
            }
        }
    }

    nonisolated private static func installChordTap(on input: AVAudioNode, format: AVAudioFormat,
                                                   deliver: @escaping @MainActor @Sendable (ChordFrame) -> Void) {
        let detector = ChordDetector(sampleRate: format.sampleRate)
        let queue = DispatchQueue(label: "fretroom.chords", qos: .userInitiated)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            let samples = InputSamples.mono(buffer)
            queue.async {
                let frames = detector.consume(samples)
                if !frames.isEmpty { DispatchQueue.main.async { for frame in frames { deliver(frame) } } }
            }
        }
    }

    private func observeChanges(engine: AVAudioEngine?, key: UUID) {
        let notify: @Sendable () -> Void = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.generation == key else { return }
                self.fail(.interrupted)
            }
        }
        if let engine {
            observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { _ in notify() }
        }
        #if os(iOS) || os(visionOS)
        interruption = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { event in
            if event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { notify() }
        }
        #endif
    }

    func play(_ plan: SoundPlan) {
        play(loops: plan.loops) { SoundMaker.wave(plan) }
    }

    func playRecording(_ data: Data) {
        play(loops: false) { data }
    }

    private func play(loops: Bool, prepare: @escaping @Sendable () -> Data) {
        stop()
        let key = generation
        mode = .preparing
        task = Task {
            let data = await Task.detached(priority: .userInitiated) { prepare() }.value
            guard generation == key else { return }
            do {
                #if os(iOS) || os(visionOS)
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playback, mode: .default)
                try session.setActive(true)
                self.sessionActive = true
                #endif
                let player = try AVAudioPlayer(data: data)
                player.numberOfLoops = loops ? -1 : 0
                guard player.play() else { fail(.output); return }
                self.player = player
                mode = .playing
                observeChanges(engine: nil, key: key)
                if !loops {
                    try await Task.sleep(for: .seconds(player.duration + 0.05))
                    if generation == key { stop() }
                }
            } catch is CancellationError { return }
            catch { fail(.output) }
        }
    }

    func analyze(_ url: URL, demonstration: DemoRecording? = nil, completion: @escaping ([Pluck]) -> Void) {
        stop()
        let key = generation
        mode = .analyzing
        task = Task {
            let read = Task.detached(priority: .userInitiated) { try RecordingReader.read(url, demonstration: demonstration) }
            do {
                let notes = try await withTaskCancellationHandler { try await read.value } onCancel: { read.cancel() }
                guard generation == key else { return }
                mode = .idle
                if notes.isEmpty { fail(.empty) } else { completion(notes) }
            } catch {
                guard generation == key else { return }
                fail((error as? RecordingError) == .long ? .tooLong : .file)
            }
        }
    }

    func speak(_ text: String, language: AppLanguage) {
        stop()
        #if os(iOS) || os(visionOS)
        speech.usesApplicationAudioSession = false
        #endif
        guard let voice = AVSpeechSynthesisVoice(language: language.voiceCode) else { issue = .voice; return }
        let line = AVSpeechUtterance(string: text)
        line.voice = voice
        line.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        speech.speak(line)
    }

    private func fail(_ problem: AudioIssue) {
        stop()
        issue = problem
    }
}
