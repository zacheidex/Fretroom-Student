import AVFoundation
import Foundation
import Testing
@testable import GuitarTeacherTwin

@MainActor
struct DemonstrationTests {
    @Test func captureTrimAuditionAndDeliverTheTeachersAudio() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try #require(Bundle.main.url(forResource: "OpenStringCall", withExtension: "wav"))
        let source = DemoRecording()
        let notes = try RecordingReader.read(file, demonstration: source)
        #expect(notes.map(\.note) == [40, 45, 50, 55, 59, 64])
        let chosen = Array(notes[1...3])
        let clip = try source.encoded(from: chosen[0].time - 0.03, until: notes[4].time - 0.012)
        let player = try AVAudioPlayer(data: clip)
        #expect((2.85...3.16).contains(player.duration))
        let tmp = root.appending(path: "trimmed.m4a")
        try clip.write(to: tmp)
        #expect(try RecordingReader.read(tmp).map(\.note) == chosen.map(\.note))
        let author = StudioLibrary(file: root.appending(path: "teacher.json"))
        var phrase = try #require(Lesson.captured(name: "Inner strings", events: chosen, bpm: 90, cue: "Sing each interval."))
        #expect(abs(phrase.notes[2].beat * 60 / 90 - (chosen[2].time - chosen[0].time)) < 0.001)
        #expect(phrase.instruction.en == "Sing each interval.")
        #expect(author.save(phrase))
        var course = TwinCourse(id: "inner-strings", title: phrase.title, teacher: .sora, lessons: [phrase], practiceStyle: .echo, masteryTarget: 91)
        let noteOnly = try CoursePack.read(author.export(course, teacher: .sora))
        #expect(noteOnly.recordings == nil && noteOnly.lessons.first?.recordingID == nil)
        let id = DemoRecording.id(for: clip)
        phrase = try #require(Lesson.captured(name: "Inner strings with audio", events: chosen, bpm: 90))
        phrase.recordingID = id
        #expect(author.save(phrase, audio: clip))
        course.lessons = [phrase]
        #expect(author.saveCourse(course, hasPass: false) == .saved)
        let delivered = try author.export(course, teacher: .sora)
        let studentFile = root.appending(path: "student.json")
        let student = StudioLibrary(file: studentFile)
        let received = try student.importPack(delivered)
        #expect(received.practiceStyle == .echo && received.goal == 91)
        #expect(received.teacher == .sora && received.lessons == [phrase])
        #expect(try student.recording(id) == clip)
        #expect(try student.importPack(delivered).id == received.id)
        #expect(student.personalCourses.count == 1)
        #expect(try StudioLibrary(file: studentFile).recording(id) == clip)
        var pack = try CoursePack.read(delivered)
        #expect(pack.version == 2 && pack.recordings?.count == 1)
        pack.recordings = nil
        #expect(throws: (any Error).self) { try student.importPack(JSONEncoder().encode(pack)) }
        pack.recordings = [id: clip + Data([0])]
        #expect(throws: (any Error).self) { try student.importPack(JSONEncoder().encode(pack)) }
        pack.recordings = [id:clip]; pack.lessons[0].recordingID = nil
        #expect(throws: (any Error).self) { try student.importPack(JSONEncoder().encode(pack)) }
        #expect(try student.recording(id) == clip && student.personalCourses == [received])
    }

    @Test func intervalFeedbackAndMasteryDistinguishTheStartingPitchFromTheMelody() throws {
        let course = TwinCourse.paths[3], lesson = course.lessons[0], beat = 60 / Double(lesson.bpm)
        func take(_ notes: [Int], at when: Date) -> PracticeTake {
            let events = zip(notes, lesson.notes).map { Pluck(pitch: Double($0), time: $1.beat * beat, level: $1.level) }
            return PracticeTake(date: when, lesson: lesson, bpm: lesson.bpm, events: events, teacher: .sora, courseID: course.id,
                                practiceStyle: .echo, usedNoteHint: true, goalAtPractice: 90)
        }
        let now = Date()
        let wrong = take([55,59,59,57,55], at: now)
        #expect(wrong.assessment.intervalScore == 50 && wrong.assessment.pitchScore == 80)
        #expect(TwinTeacher.sora.advice(wrong.assessment,.english).contains("up 4 semitones"))
        #expect(TwinTeacher.sora.advice(wrong.assessment,.chinese).contains("上行 2 个半音"))
        #expect(TwinTeacher.sora.advice(wrong.assessment,.korean).contains("반음 4개 위"))
        let clean = take(lesson.notes.map(\.midi), at: now.addingTimeInterval(2))
        let moved = take(lesson.notes.map { $0.midi + 1 }, at: now.addingTimeInterval(3))
        #expect(moved.assessment.intervalScore == 100 && moved.assessment.pitchScore == 0)
        for shift in [-5, 5] {
            let open = Lesson.catalog[0]
            let movedOpen = Assessment(target: open.notes, played: open.notes.map { Pluck(pitch: Double($0.midi + shift), time: $0.beat) }, bpm: open.bpm)
            #expect(movedOpen.intervalScore == 100 && movedOpen.pitchScore == 0 && movedOpen.rhythmScore == 100)
        }
        #expect(TwinTeacher.sora.advice(moved.assessment, .english).contains("Start on G3"))
        #expect(TwinTeacher.sora.followUp(on: clean, after: wrong, .english)?.contains("corrected the interval") == true)
        let short = Assessment(target: lesson.notes, played: Array(clean.events.dropLast()), bpm: lesson.bpm)
        #expect(short.intervalScore == 75)
        #expect(StudioLibrary.meetsGoal(short, lesson: lesson, teacher: .sora, target: 70))
        #expect(!StudioLibrary.meetsGoal(short, lesson: lesson, teacher: .sora, target: 82))
        #expect(!StudioLibrary.meetsGoal(moved.assessment, lesson: lesson, teacher: .sora, target: 65))
        let receipt = try #require(PracticeReturn(take: clean, course: course, learner: "Aria"))
        let read = try PracticeReturn.read(JSONEncoder().encode(receipt))
        #expect(read.intervalAccuracy == 100 && read.targetPercent == 90 && read.goalMet == true && read.usedNoteHint == true)
        #expect(clean.practiceReport(.english).contains("Note hint used"))
        let legacy = try CoursePack.read(JSONEncoder().encode(CoursePack(course: TwinCourse.paths[0], teacher: .jun)))
        #expect(legacy.version == 1 && legacy.masteryTarget == nil && legacy.practiceStyle == nil)
    }

    @Test func exportAPlayableEarClassroom() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = StudioLibrary(file: root.appending(path: "author.json"))
        let source = DemoRecording()
        let file = try #require(Bundle.main.url(forResource: "OpenStringCall", withExtension: "wav"))
        let heard = try RecordingReader.read(file, demonstration: source)
        #expect(heard.count == 6)
        let clip = try source.encoded(from: 0, until: nil)
        let exercise = Lesson(id: "open-call", title: Words("Open-string call", "空弦应答", "개방현 부르기"),
                              instruction: Words("Listen to the six-note sample, then play it back by ear.", "听六个音的示例，再凭听觉跟弹。", "여섯 음의 샘플을 듣고 귀로 따라 연주하세요."),
                              family: .warmup, bpm: 60, notes: Lesson.catalog[0].notes, recordingID: DemoRecording.id(for: clip))
        #expect(store.save(exercise, audio: clip))
        let course = TwinCourse(id: "sora-open-call", title: Words("Sora’s listening room", "素拉的听奏课堂", "소라의 청음 교실"),
                                teacher: .sora, lessons: [exercise] + TwinCourse.paths[3].lessons, practiceStyle: .echo, masteryTarget: 90)
        let data = try store.export(course, teacher: .sora)
        let html = try BrowserLesson.page(pack: data)
        #expect(String(decoding: html, as: UTF8.self).contains("data:image/jpeg;base64,"))
        if #available(macOS 15, iOS 18, *) {
            Attachment.record(data, named: "Sora-listening-room.fretroom")
            Attachment.record(html, named: "Sora-listening-room.html")
        }
    }
}
