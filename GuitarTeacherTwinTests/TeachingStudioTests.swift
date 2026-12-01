import AVFoundation
import StoreKitTest
import Testing
@testable import GuitarTeacherTwin

private final class TestBundleMarker: NSObject {}

@MainActor
struct TeachingStudioTests {
    private func played(_ lesson: Lesson, gain: Double = 1) -> [Pluck] {
        lesson.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat * 60 / Double(lesson.bpm), level: ($0.level ?? 0.15) * gain) }
    }

    @Test func sameRecordingProducesDistinctActionableMultilingualReviews() throws {
        let l = Lesson.catalog[0]
        let url = try #require(Bundle.main.url(forResource: "SampleTake", withExtension: "wav"))
        let take = PracticeTake(lesson: l, bpm: 60, events: try RecordingReader.read(url))
        for language in AppLanguage.allCases {
            let pitch = TwinTeacher.jun.advice(take.assessment, language)
            let rhythm = TwinTeacher.maya.advice(take.assessment, language)
            #expect(pitch.contains("D♯3"))
            #expect(pitch != rhythm)
            #expect(rhythm.contains("264") || rhythm.contains("263"))
            #expect(take.practiceReport(language).contains("D♯3"))
        }
        let focus = try #require(l.excerpt(around: 2))
        #expect(focus.range == 1...3)
        #expect(focus.lesson.notes.map(\.midi) == [45, 50, 55])
        #expect(focus.lesson.notes.first?.beat == 0)
        #expect(TwinTeacher.jun.slowerTempo(60) == 51)
        #expect(TwinTeacher.maya.slowerTempo(60) == 45)
        let fixed = PracticeTake(lesson: l, bpm: 60, events: played(l))
        #expect(TwinTeacher.jun.followUp(on: fixed, after: take, .english)?.contains("corrected note 3") == true)
    }

    @Test func capturedAccentsAreGainInvariantAndProduceAFocusedDrill() throws {
        let lesson = Lesson.catalog[7]
        var hits = played(lesson, gain: 2.3)
        let captured = try #require(Lesson.captured(name: "Teacher demo", events: hits))
        #expect(captured.notes.map(\.level) == hits.map(\.level))
        #expect(AccentDifference.strongest(in: Assessment(target: lesson.notes, played: hits, bpm: lesson.bpm)) == nil)
        hits[2].level = 0.12
        let first = PracticeTake(lesson: lesson, bpm: lesson.bpm, events: hits, teacher: .theo)
        #expect(TwinTeacher.theo.priority(in: first.assessment)?.id == 2)
        #expect(TwinTeacher.theo.advice(first.assessment, .english).contains("note 3"))
        let second = PracticeTake(lesson: lesson, bpm: lesson.bpm, events: played(lesson), teacher: .theo)
        #expect(TwinTeacher.theo.followUp(on: second, after: first, .english)?.contains("now follows") == true)
        #expect(lesson.excerpt(around: 2)?.lesson.notes.map(\.level) == Array(lesson.notes[1...3]).map(\.level))
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = StudioLibrary(file: file)
        let path = TwinCourse.paths[2]
        var off = first, fixed = second
        off.courseID = path.id; fixed.courseID = path.id
        #expect(store.save(off) && !store.mastered(lesson, in: path))
        #expect(store.save(fixed) && store.mastered(lesson, in: path))
    }

    @Test func authorReceiveUpdateAndPracticeCourseAcrossTwoLibraries() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let author = StudioLibrary(file: folder.appending(path: "author"))
        let studentFile = folder.appending(path: "student")
        let student = StudioLibrary(file: studentFile)
        var tutor = TwinTeacher.theo
        tutor.id = "teacher-1"; tutor.name = Words("Ari", "阿里", "아리")
        #expect(author.saveTeacher(tutor, hasPass: false) == .saved)
        var another = tutor; another.id = "teacher-2"
        #expect(author.saveTeacher(another, hasPass: false) == .needsPass)
        #expect(author.saveTeacher(another, hasPass: true) == .saved)
        another.retryPercent = 65
        #expect(author.saveTeacher(another, hasPass: false) == .saved)
        let note = "Lift the melody on the third note."
        let lesson = Lesson.catalog[7]
        var c = TwinCourse(id: "course-melody", title: Words("Melody", "旋律", "선율"), teacher: tutor,
                           lessons: [lesson, Lesson.catalog[8]], chordSequence: [.A, .Am], assignmentNote: note)
        #expect(author.saveCourse(c, hasPass: false) == .saved)
        #expect(author.activeCourse.id == c.id)
        let data = try JSONEncoder().encode(CoursePack(course: c, teacher: tutor))
        let packURL = folder.appending(path: "melody.fretroom")
        try data.write(to: packURL)
        let received = try student.importPack(CoursePack.data(from: packURL))
        #expect(received.id != c.id && received.receivedFrom == c.id)
        #expect(received.chordSequence == [.A, .Am] && received.assignmentNote == note)
        #expect(student.teacher(for: received).id == "shared-teacher-1")
        var past = PracticeTake(lesson: lesson, bpm: lesson.bpm, events: played(lesson), teacher: received.teacher,
                                courseID: received.id, assignmentNote: received.assignmentNote)
        past.date = Date.now.addingTimeInterval(-9 * 86400)
        #expect(student.save(past))
        #expect(student.next(in: received) == c.lessons[1])
        student.assign(.maya, to: received)
        #expect(student.teacher(for: received) == .maya)
        #expect(student.takes.first?.instructor == received.teacher)
        let receipt = try #require(PracticeReturn(take: past, course: received, learner: "Lee"))
        let returnedURL = folder.appending(path: "Lee.fretreview")
        try JSONEncoder().encode(receipt).write(to: returnedURL)
        #expect(try author.openFile(returnedURL).id == c.id)
        _ = try author.openFile(returnedURL)
        #expect(author.returns(for: c) == [receipt])
        #expect(author.takes.isEmpty && author.summaryCSV.contains("received_practice_reports,1"))
        var changed = c; changed.id = "more"; changed.teacher = another
        #expect(author.saveCourse(changed, hasPass: false) == .needsPass)
        #expect(author.saveCourse(changed, hasPass: true) == .saved)
        _ = try student.importPack(JSONEncoder().encode(CoursePack(course: changed, teacher: another)))
        c.title = Words("Revised", "修改版", "개정판")
        #expect(try student.importPack(JSONEncoder().encode(CoursePack(course: c, teacher: tutor))).id == received.id)
        let reloaded = StudioLibrary(file: studentFile)
        #expect(reloaded.personalCourses.count == 2 && reloaded.takes == [past])
        #expect(reloaded.teacher(for: reloaded.activeCourse) == .maya)
        #expect(reloaded.summaryCSV.contains("received_courses,2"))
        #expect(!reloaded.summaryCSV.contains("Ari"))
        var next = past; next.id = UUID(); next.date = .now
        #expect(reloaded.save(next))
        #expect(reloaded.summaryCSV.contains("returned_at_least_7_days_later,1"))
        #expect(reloaded.summaryCSV.contains("same_tempo_comparisons,1"))
        next.teacher = .jun
        #expect(reloaded.previous(for: next) == nil)
    }

    @Test func unsafeAndOversizedPacksAreRejectedWithoutChangingExistingCourses() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let store = StudioLibrary(file: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let c = TwinCourse.paths[0]
        var p = CoursePack(course: c, teacher: .jun)
        p.lessons = [c.lessons[0], c.lessons[0]]
        #expect(throws: (any Error).self) { try store.importPack(JSONEncoder().encode(p)) }
        p.lessons = c.lessons; p.version = 7
        #expect(throws: (any Error).self) { try store.importPack(JSONEncoder().encode(p)) }
        #expect(throws: (any Error).self) { try store.importPack(Data(repeating: 0, count: CoursePack.byteLimit + 1)) }
        #expect(store.courses == TwinCourse.paths)
        let legacy = Data(#"{"phrases":[],"takes":[]}"#.utf8)
        try legacy.write(to: file)
        #expect(StudioLibrary(file: file).teachers == TwinTeacher.faculty)
        #expect(!StudioLibrary(file: file).storageError)
    }

    @Test func exportedBrowserClassroomContainsNativeCourseAndRunsWithoutSidecarFiles() throws {
        let course = TwinCourse.paths[0]
        let page = try BrowserLesson.page(for: course, teacher: course.teacher)
        let html = String(decoding: page, as: UTF8.self)
        #expect(!html.contains("<script src="))
        #expect(html.contains("data:image/jpeg;base64,"))
        #expect(html.contains("Acoustic foundations") && html.contains("C major ascent"))
        if #available(iOS 18, macOS 15, *) { Attachment.record(page, named: "Fretroom-Classroom.html") }
        let pack = try JSONEncoder().encode(CoursePack(course: TwinCourse.paths[1], teacher: .maya))
        if #available(iOS 18, macOS 15, *) { Attachment.record(pack, named: "In-the-pocket.fretroom") }
        var authored = course
        authored.assignmentNote = "Keep < and > in my exercise."
        let escaped = try String(decoding: BrowserLesson.page(for: authored, teacher: .maya), as: UTF8.self)
        #expect(escaped.contains("Keep \\u003c and \\u003e in my exercise."))
    }

    @Test func nativeTeacherOpensAnActualBrowserSubmission() throws {
        let url = try #require(Bundle(for: TestBundleMarker.self).url(forResource: "BrowserPracticeResult", withExtension: "fretreview"))
        let storage = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: storage) }
        let teacher = StudioLibrary(file: storage)
        let course = try teacher.openFile(url)
        let result = try #require(teacher.returns(for: course).first)
        #expect(course.id == "first-steps" && result.lessonID == "open")
        #expect(result.pitch == 83 && result.rhythm == 80 && result.bpm == 60)
        #expect(result.advice.ko.contains("D♯3") && result.learner == "Test learner")
        #expect(teacher.takes.isEmpty && teacher.practiceDates.isEmpty)
    }

    @Test func teacherReceivesTheActualEarTrainingBrowserResult() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let store = StudioLibrary(file: file)
        let lesson = Lesson(id: "open-call", title: Words("Open-string call", "空弦应答", "개방현 부르기"),
                            instruction: Lesson.catalog[0].instruction, family: .warmup, bpm: 60, notes: Lesson.catalog[0].notes)
        let course = TwinCourse(id: "sora-open-call", title: lesson.title, teacher: .sora, lessons: [lesson], practiceStyle: .echo, masteryTarget: 90)
        #expect(store.saveCourse(course, hasPass: false) == .saved)
        let url = try #require(Bundle(for: TestBundleMarker.self).url(forResource: "EchoPracticeResult", withExtension: "fretreview"))
        #expect(try store.openFile(url).id == course.id)
        _ = try store.openFile(url)
        let received = store.returns(for: course)
        let result = try #require(received.first)
        #expect(received.count == 1 && result.learner == "Test learner")
        #expect(result.pitch == 83 && result.rhythm == 80 && result.intervalAccuracy == 60)
        #expect(result.usedNoteHint == true && result.targetPercent == 90 && result.goalMet == false)
        #expect(result.advice.zh.contains("上行 6 个半音") && store.takes.isEmpty)
    }

    private func analyzeChord(_ plan: SoundPlan) throws -> [OpenChord] {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".wav")
        defer { try? FileManager.default.removeItem(at: url) }
        try SoundMaker.wave(plan).write(to: url)
        let file = try AVAudioFile(forReading: url)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let detector = ChordDetector(sampleRate: file.processingFormat.sampleRate)
        let pcm = InputSamples.mono(buffer)
        var found: [OpenChord] = []
        for start in stride(from: 0, to: pcm.count, by: 997) {
            let frames = detector.consume(Array(pcm[start..<min(start + 997, pcm.count)]))
            found += frames.compactMap(\.chord)
        }
        return found
    }

    @Test func eightSampledStrumsAndTheirMajorMinorNeighbours() throws {
        for chord in OpenChord.allCases {
            let result = try analyzeChord(.strum(chord))
            #expect(result.contains(chord), "Unheard chord \(chord), detections \(result)")
            #expect(Set(result).subtracting([chord]).isEmpty, "Wrong recognition for \(chord): \(result)")
        }
        for n in Guitar.strings {
            #expect(try analyzeChord(.phrase([Pluck(pitch: Double(n), time: 0)])).isEmpty)
        }
        let detector = ChordDetector(sampleRate: 48_000)
        #expect(detector.consume(Array(repeating: 0, count: 48_000)).allSatisfy { $0.chord == nil })
    }

    @Test func chordExerciseCountsAttacksAndPersistsOnlyPlayedSessions() {
        var drill = ChordDrill(targets: [.Am, .Am, .C])
        for chord in [OpenChord.A, .A, .Am, .Am] { drill.hear(ChordFrame(chord: chord, level: 0.2)) }
        #expect(drill.position == 1 && drill.attempts.count == 2)
        for _ in 0...2 { drill.hear(ChordFrame(chord: nil, level: 0)) }
        drill.hear(ChordFrame(chord: .Am, level: 0.3))
        drill.hear(ChordFrame(chord: .C, level: 0.3))
        #expect(drill.target == nil)
        let f = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: f) }
        let library = StudioLibrary(file: f)
        library.saveChord(ChordPractice(attempts: []))
        #expect(library.chordJournal.isEmpty)
        library.saveChord(ChordPractice(attempts: drill.attempts))
        let stored = StudioLibrary(file: f)
        #expect(stored.chordJournal.first?.correct == 3)
        #expect(stored.practiceDates.count == 1 && stored.summaryCSV.contains("chord_sessions,1"))
    }

    #if os(macOS)
    // The shared StoreKit client is exercised on macOS. iOS 26.3's CLI simulator rejects SKTestSession configuration (FB22237318).
    @Test func localStoreKitPurchaseRelaunchAndRevocation() async throws {
        let config = try #require(Bundle(for: TestBundleMarker.self).url(forResource: "StudioTesting", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: config)
        session.disableDialogs = true
        session.clearTransactions()
        defer { session.clearTransactions() }
        let pass = StudioPass()
        await pass.load()
        try #require(pass.product?.id == StudioPass.productID)
        #expect(!pass.unlocked)
        await pass.purchase()
        #expect(pass.unlocked)
        let fresh = StudioPass()
        await fresh.refresh()
        #expect(fresh.unlocked)
        await fresh.restore()
        #expect(fresh.notice == .restored)
        let tx = try #require(session.allTransactions().first)
        try session.refundTransaction(identifier: tx.identifier)
        for _ in 0..<50 {
            await fresh.refresh()
            if !fresh.unlocked { break }
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(!fresh.unlocked)
    }
    #endif
}
