import AVFoundation
import Foundation
import Testing
@testable import GuitarTeacherTwin

struct GuitarTeacherTwinTests {
    private func stringTone(_ pitch: Double, seconds: Double, rate: Double, strength: Double = 0.2) -> [Float] {
        let hz = Guitar.frequency(pitch)
        return (0..<Int(rate * seconds)).map { index in
            let t = Double(index) / rate
            let phase = 2 * Double.pi * hz * t
            // The second harmonic is deliberately stronger than the fundamental.
            let signal = 0.48 * sin(phase) + sin(2 * phase) + 0.54 * sin(3 * phase)
            return Float(strength * min(1, t * 250) * exp(-5.5 * t) * signal)
        }
    }

    private func analyze(_ pcm: [Float], rate: Double) -> [SignalFrame] {
        let tracker = PitchTracker(sampleRate: rate)
        return stride(from: 0, to: pcm.count, by: 703).flatMap { start in
            tracker.consume(Array(pcm[start..<min(pcm.count, start + 703)]))
        }
    }

    @Test(arguments: [44_100.0, 48_000.0])
    func sixOpenStringsStayInTheRightOctave(sampleRate: Double) throws {
        for note in Guitar.strings {
            let frames = analyze(stringTone(Double(note) + 0.14, seconds: 0.6, rate: sampleRate), rate: sampleRate)
            let frequencies = frames.compactMap(\.frequency).sorted()
            #expect(!frequencies.isEmpty)
            let hit = try #require(frames.compactMap(\.attack).first)
            #expect(frames.compactMap(\.attack).count == 1)
            #expect(hit.note == note)
            if !frequencies.isEmpty {
                #expect(abs(Guitar.midi(frequencies[frequencies.count / 2]) - Double(note) - 0.14) < 0.07)
            }
        }
    }

    @Test func repeatedPlucksAndLegatoPitchChanges() {
        let rate = 48_000.0
        let pitches = [45, 45, 47, 50]
        let samples = pitches.flatMap { stringTone(Double($0), seconds: 0.36, rate: rate) }
        let attacks = analyze(samples, rate: rate).compactMap(\.attack)
        #expect(attacks.map(\.note) == pitches)
        for (i, attack) in attacks.enumerated() {
            #expect(abs(attack.time - Double(i) * 0.36) < 0.07)
        }
    }

    @Test func silenceAndUnpitchedNoiseMakeNoNotes() {
        var state: UInt32 = 827
        let noise = (0..<24_000).map { _ -> Float in
            state = state &* 1_664_525 &+ 1_013_904_223
            return (Float(state >> 8) / Float(0xffffff) - 0.5) * 0.035
        }
        let frames = analyze(Array(repeating: 0, count: 8000) + noise, rate: 48_000)
        #expect(frames.compactMap(\.attack).isEmpty)
    }

    @MainActor @Test func alignmentRecoversAfterExtraAndMissingNotes() {
        let notes = Lesson.catalog[0].notes
        let hits: [Pluck] = [(40.0, 2.0), (45, 3), (70, 3.37), (55, 5.32), (58, 6), (64, 7)].map { Pluck(pitch: $0.0, time: $0.1) }
        let analysis = Assessment(target: notes, played: hits, bpm: 60)
        #expect(analysis.extras == 1)
        #expect(analysis.rows[2].played == nil)
        #expect(analysis.rows[3].pitchOK && !analysis.rows[3].timeOK)
        #expect(analysis.rows[4].played?.note == 58 && !analysis.rows[4].pitchOK)
        #expect(analysis.rows[5].pitchOK && analysis.rows[5].timeOK)
        #expect(analysis.rows[0].timingError == nil)
        #expect(analysis.score < 100)
    }

    @MainActor @Test func openingMistakesDoNotShiftTheWholePhrase() {
        let target = Lesson.catalog[0].notes
        let clean = target.map { Pluck(pitch: Double($0.midi), time: $0.beat + 2) }
        let pickup = Assessment(target: target, played: [Pluck(pitch: 67, time: 1.4)] + clean, bpm: 60)
        #expect(pickup.extras == 1 && pickup.rows.allSatisfy(\.pitchOK))
        let missed = Assessment(target: target, played: Array(clean.dropFirst()), bpm: 60)
        #expect(missed.rows[0].played == nil)
        #expect(missed.rows.dropFirst().allSatisfy { $0.pitchOK && $0.timeOK })
    }

    @MainActor @Test func audioFileToLocalizedReviewAndPersistentJournal() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "take.wav")
        let lesson = Lesson.catalog[0]
        var events = lesson.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat + 0.2) }
        events[2] = Pluck(pitch: 51, time: 2.46)
        try SoundMaker.wave(.phrase(events)).write(to: url)
        let heard = try RecordingReader.read(url)
        #expect(heard.map(\.note) == [40, 45, 51, 55, 59, 64])
        let take = PracticeTake(lesson: lesson, bpm: lesson.bpm, events: heard)
        let review = take.assessment
        #expect(review.pitchScore == 83)
        #expect(review.rhythmScore == 80)
        #expect((review.rows[2].timingError ?? 0) > 0.22)
        for language in AppLanguage.allCases {
            #expect(Coach.advice(review, language).contains("D♯3"))
            #expect(Coach.advice(review, language).contains("D3"))
        }

        let file = directory.appending(path: "library.json")
        let store = StudioLibrary(file: file)
        #expect(store.save(take))
        #expect(store.save(take))
        let saved = StudioLibrary(file: file)
        #expect(saved.takes == [take])
        #expect(saved.recommendation.id == lesson.id)
    }

    @MainActor @Test func allBuiltInExamplesCanBeHeardAndScored() throws {
        _ = try #require(Bundle.main.url(forResource: "SteelStrings", withExtension: "wav"))
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        for lesson in Lesson.catalog {
            let notes = lesson.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat * 60 / Double(lesson.bpm), level: $0.level) }
            try SoundMaker.wave(.phrase(notes)).write(to: url)
            let heard = try RecordingReader.read(url)
            #expect(heard.map(\.note) == lesson.notes.map(\.midi), "Reference phrase: \(lesson.id)")
            let review = Assessment(target: lesson.notes, played: heard, bpm: lesson.bpm)
            #expect(review.score == 100)
            if lesson.notes.allSatisfy({ $0.level != nil }) {
                #expect(AccentDifference.strongest(in: review) == nil, "Reference dynamics for \(lesson.id): \(AccentDifference.deviations(in: review).map(\.decibels))")
            }
        }
    }

    @MainActor @Test func audioEngineTapRecognizesAnInstrumentOnTheSecondChannel() async throws {
        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let pcm = [40.0, 45.0, 50.0].flatMap { stringTone($0, seconds: 0.42, rate: 48_000) }
        let source = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(pcm.count)))
        source.frameLength = source.frameCapacity
        let channels = try #require(source.floatChannelData)
        channels[0].initialize(repeating: 0, count: pcm.count)
        pcm.withUnsafeBufferPointer { channels[1].update(from: $0.baseAddress!, count: pcm.count) }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 1024)
        var heard: [Pluck] = []
        StudioAudio.installInputTap(on: engine.mainMixerNode, format: format) { frames in
            heard.append(contentsOf: frames.compactMap(\.attack))
        }
        defer { engine.stop(); engine.mainMixerNode.removeTap(onBus: 0) }
        try engine.start()
        try render(source, using: node, in: engine)
        for _ in 0..<100 where heard.count < 3 { try await Task.sleep(for: .milliseconds(20)) }
        #expect(heard.map(\.note) == [40, 45, 50])
    }

    private func render(_ source: AVAudioPCMBuffer, using node: AVAudioPlayerNode, in engine: AVAudioEngine) throws {
        node.scheduleBuffer(source)
        node.play()
        let output = try #require(AVAudioPCMBuffer(pcmFormat: source.format, frameCapacity: 1024))
        for _ in 0..<(Int(source.frameLength) / 1024 + 12) { _ = try engine.renderOffline(1024, to: output) }
    }

    @MainActor @Test func aTeachersPhrasePreservesSpacingAndCanBePracticedAtAnotherTempo() throws {
        let events = [Pluck(pitch: 52.04, time: 4.2), Pluck(pitch: 54.93, time: 4.95), Pluck(pitch: 57, time: 6.2)]
        let phrase = try #require(Lesson.captured(name: "세 음", events: events))
        #expect(phrase.notes.map(\.midi) == [52, 55, 57])
        #expect(phrase.notes.map(\.beat) == [0, 0.75, 2])
        let faster = phrase.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat * 0.5 + 3) }
        #expect(Assessment(target: phrase.notes, played: faster, bpm: 120).score == 100)
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = StudioLibrary(file: file)
        #expect(store.save(phrase))
        #expect(StudioLibrary(file: file).phrases.first == phrase)
    }

    @MainActor @Test func emptyTakesAreNotSavedAndExistingUnreadableDataIsPreserved() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = Data("old unreadable data".utf8)
        try data.write(to: file)
        let store = StudioLibrary(file: file)
        #expect(store.storageError)
        #expect(!store.save(PracticeTake(lesson: Lesson.catalog[0], bpm: 60, events: [])))
        #expect(!store.save(PracticeTake(lesson: Lesson.catalog[0], bpm: 60, events: [Pluck(pitch: 40, time: 0)])))
        #expect(try Data(contentsOf: file) == data)
    }

    @MainActor @Test func aCleanTakeUnlocksTheNextRecommendation() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = StudioLibrary(file: file)
        let lesson = store.recommendation
        let events = lesson.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat * 60 / Double(lesson.bpm)) }
        #expect(store.save(PracticeTake(lesson: lesson, bpm: lesson.bpm, events: events)))
        #expect(store.recommendation == Lesson.catalog[1])
    }
}
