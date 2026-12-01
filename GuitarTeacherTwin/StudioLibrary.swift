import Foundation
import Observation

@Observable
final class StudioLibrary {
    private struct Archive: Codable {
        var phrases: [Lesson] = []
        var takes: [PracticeTake] = []
        // Optional additions let the original two-field archive decode without rewriting it.
        var teachers: [TwinTeacher]?
        var courses: [TwinCourse]?
        var assignments: [String: String]?
        var activeCourse: String?
        var chords: [ChordPractice]?
        var exportedPacks: Int?
        var submissions: [PracticeReturn]?
    }

    private var archive = Archive()
    private let file: URL
    private var readable = true
    var storageError = false

    init(file: URL? = nil) {
        self.file = file ?? URL.applicationSupportDirectory
            .appending(path: "Fretroom", directoryHint: .isDirectory).appending(path: "studio-v1.json")
        guard FileManager.default.fileExists(atPath: self.file.path) else { return }
        do { archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: self.file)) }
        catch { readable = false; storageError = true }
    }
    static func appLibrary() -> StudioLibrary {
        #if DEBUG
        if let id = testLibraryID {
            return StudioLibrary(file: URL.cachesDirectory.appending(path: "test-library-" + id.uuidString + ".json"))
        }
        #endif
        return StudioLibrary()
    }
    #if DEBUG
    static var testLibraryID: UUID? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let flag = arguments.firstIndex(of: "-FretroomTestLibrary"), arguments.indices.contains(flag + 1) else { return nil }
        return UUID(uuidString: arguments[flag + 1])
    }
    #endif

    var phrases: [Lesson] { archive.phrases }
    var takes: [PracticeTake] { archive.takes }
    var personalTeachers: [TwinTeacher] { archive.teachers ?? [] }
    var personalCourses: [TwinCourse] { archive.courses ?? [] }
    var courses: [TwinCourse] { TwinCourse.paths + personalCourses }
    var chordJournal: [ChordPractice] { archive.chords ?? [] }
    func returns(for course: TwinCourse) -> [PracticeReturn] {
        (archive.submissions ?? []).filter { $0.courseID == (course.receivedFrom ?? course.id) }.sorted { $0.date > $1.date }
    }

    func openFile(_ url: URL) throws -> TwinCourse {
        let review = url.pathExtension.lowercased() == "fretreview"
        let data = try CoursePack.data(from: url, limit: review ? 16_384 : CoursePack.byteLimit)
        return review ? try importReview(data) : try importPack(data)
    }

    func importReview(_ data: Data) throws -> TwinCourse {
        let receipt = try PracticeReturn.read(data)
        guard let course = courses.first(where: { $0.id == receipt.courseID }) ?? personalCourses.first(where: { $0.receivedFrom == receipt.courseID })
        else { throw CoursePack.Problem.invalid }
        var submissions = archive.submissions ?? []
        if submissions.contains(where: { $0.id == receipt.id && $0.courseID == receipt.courseID }) { return course }
        submissions.append(receipt)
        var next = archive
        next.submissions = submissions
        guard persist(next) else { throw CocoaError(.fileWriteUnknown) }
        return course
    }
    var teachers: [TwinTeacher] {
        var list = TwinTeacher.faculty + personalTeachers
        for c in personalCourses where !list.contains(where: { $0.id == c.teacher.id }) { list.append(c.teacher) }
        return list
    }
    var activeCourse: TwinCourse { courses.first { $0.id == archive.activeCourse } ?? TwinCourse.paths[0] }
    var recommendation: Lesson {
        if archive.activeCourse == nil, let last = takes.first, last.courseID == nil {
            if last.assessment.score < 82 { return last.lesson }
            if let i = Lesson.catalog.firstIndex(where: { $0.id == last.lesson.id }) { return Lesson.catalog[(i + 1) % Lesson.catalog.count] }
        }
        return next(in: activeCourse)
    }

    func context(for lesson: Lesson) -> TwinCourse? {
        if activeCourse.lessons.contains(lesson) { return activeCourse }
        return courses.first { $0.lessons.contains(lesson) }
    }
    func teacher(for course: TwinCourse?) -> TwinTeacher {
        guard let course else { return .jun }
        if let id = archive.assignments?[course.id], id != course.teacher.id,
           let selected = teachers.first(where: { $0.id == id }) { return selected }
        if course.receivedFrom == nil, let author = personalTeachers.first(where: { $0.id == course.teacher.id }) { return author }
        return course.teacher
    }
    func mastered(_ lesson: Lesson, in course: TwinCourse) -> Bool {
        guard let take = takes.first(where: { $0.courseID == course.id && $0.lesson == lesson && $0.parentLessonID == nil }) else { return false }
        let assessment = take.assessment
        return Self.meetsGoal(assessment, lesson: lesson, teacher: teacher(for: course), target: course.goal)
    }

    static func meetsGoal(_ assessment: Assessment, lesson: Lesson, teacher: TwinTeacher, target: Int) -> Bool {
        guard assessment.score >= target else { return false }
        switch teacher.focus {
        case .pitch: return assessment.pitchScore >= target
        case .rhythm: return (assessment.rhythmScore ?? 0) >= target
        case .ear: return (assessment.intervalScore ?? 0) >= target
        case .expression:
            guard lesson.notes.compactMap(\.level).count >= 3 else { return true }
            let accents = AccentDifference.deviations(in: assessment)
            return accents.count >= 3 && accents.allSatisfy { abs($0.decibels) < 4 }
        }
    }
    func next(in course: TwinCourse) -> Lesson {
        course.lessons.first { !mastered($0, in: course) } ?? course.lessons.first ?? Lesson.catalog[0]
    }
    func previous(for take: PracticeTake) -> PracticeTake? {
        takes.first { $0.date < take.date && $0.courseID == take.courseID && $0.lesson == take.lesson && $0.instructor.id == take.instructor.id && $0.bpm == take.bpm }
    }
    @discardableResult func activate(_ course: TwinCourse) -> Bool {
        var next = archive
        next.activeCourse = course.id
        return persist(next)
    }
    func assign(_ teacher: TwinTeacher, to course: TwinCourse) {
        var next = archive
        var assignments = next.assignments ?? [:]
        assignments[course.id] = teacher.id
        next.assignments = assignments
        _ = persist(next)
    }
    enum Change: Equatable { case saved, needsPass, invalid, storage }
    func saveTeacher(_ teacher: TwinTeacher, hasPass: Bool) -> Change {
        guard !teacher.name.en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              teacher.name.en.count <= 80, teacher.cue.en.count <= 400, (55...95).contains(teacher.retryPercent) else { return .invalid }
        var profiles = personalTeachers
        if let i = profiles.firstIndex(where: { $0.id == teacher.id }) { profiles[i] = teacher }
        else {
            guard !teachers.contains(where: { $0.id == teacher.id }) else { return .invalid }
            guard hasPass || profiles.isEmpty else { return .needsPass }
            profiles.append(teacher)
        }
        var next = archive
        next.teachers = profiles
        return persist(next) ? .saved : .storage
    }
    func saveCourse(_ course: TwinCourse, hasPass: Bool) -> Change {
        guard course.receivedFrom == nil, (try? export(course, teacher: course.teacher)) != nil else { return .invalid }
        var list = personalCourses
        if let i = list.firstIndex(where: { $0.id == course.id && $0.receivedFrom == nil }) { list[i] = course }
        else {
            guard !courses.contains(where: { $0.id == course.id }) else { return .invalid }
            guard hasPass || !list.contains(where: { $0.receivedFrom == nil }) else { return .needsPass }
            list.append(course)
        }
        var next = archive
        next.courses = list
        next.assignments?.removeValue(forKey: course.id)
        next.activeCourse = course.id
        return persist(next) ? .saved : .storage
    }
    func importPack(_ data: Data) throws -> TwinCourse {
        let pack = try CoursePack.read(data)
        var teacher = pack.teacher
        if let builtIn = TwinTeacher.faculty.first(where: { $0.id == teacher.id && $0 == teacher }) { teacher = builtIn }
        else {
            let sourceID = teacher.id.hasPrefix("shared-") ? String(teacher.id.dropFirst(7)) : teacher.id
            teacher.id = "shared-" + sourceID
        }
        var list = personalCourses
        let existing = list.firstIndex { $0.receivedFrom == pack.courseID }
        let course = TwinCourse(id: existing.map { list[$0].id } ?? UUID().uuidString, title: pack.title,
                                teacher: teacher, lessons: pack.lessons, receivedFrom: pack.courseID, chordSequence: pack.chordSequence,
                                assignmentNote: pack.assignmentNote, practiceStyle: pack.practiceStyle, masteryTarget: pack.masteryTarget)
        if let existing { list[existing] = course } else { list.append(course) }
        var next = archive
        next.courses = list
        next.activeCourse = course.id
        guard commit(next, recordings: pack.recordings ?? [:]) else { throw CocoaError(.fileWriteUnknown) }
        return course
    }
    private var recordingsFolder: URL {
        file.deletingLastPathComponent().appending(path: file.deletingPathExtension().lastPathComponent + "-recordings", directoryHint: .isDirectory)
    }
    func recording(_ id: String) throws -> Data {
        guard DemoRecording.validID(id) else { throw CoursePack.Problem.invalid }
        let data = try Data(contentsOf: recordingsFolder.appending(path: id + ".m4a"))
        guard DemoRecording.matches(id: id, data: data) else { throw CoursePack.Problem.invalid }
        return data
    }
    func export(_ course: TwinCourse, teacher: TwinTeacher) throws -> Data {
        var pack = CoursePack(course: course, teacher: teacher)
        let ids = Set(course.lessons.compactMap(\.recordingID))
        if !ids.isEmpty { pack.recordings = try Dictionary(uniqueKeysWithValues: ids.map { ($0, try recording($0)) }) }
        let data = try JSONEncoder().encode(pack)
        _ = try CoursePack.read(data)
        return data
    }
    private func commit(_ next: Archive, recordings: [String: Data]) -> Bool {
        guard !recordings.isEmpty else { return persist(next) }
        guard readable else { storageError = true; return false }
        var added: [URL] = []
        do {
            try FileManager.default.createDirectory(at: recordingsFolder, withIntermediateDirectories: true)
            for (id, data) in recordings {
                guard DemoRecording.matches(id: id, data: data), DemoRecording.isPlayable(data) else { throw CoursePack.Problem.invalid }
                let url = recordingsFolder.appending(path: id + ".m4a")
                if let existing = try? recording(id), existing == data { continue }
                let isNew = !FileManager.default.fileExists(atPath: url.path)
                try data.write(to: url, options: .atomic)
                if isNew { added.append(url) }
            }
            if persist(next) { return true }
        } catch { storageError = true }
        for url in added { try? FileManager.default.removeItem(at: url) }
        return false
    }
    func recordExport() {
        var next = archive
        next.exportedPacks = (next.exportedPacks ?? 0) + 1
        _ = persist(next)
    }
    func saveChord(_ result: ChordPractice) {
        guard !result.attempts.isEmpty else { return }
        var next = archive
        next.chords = [result] + chordJournal
        _ = persist(next)
    }
    var practiceDates: [Date] { takes.map(\.date) + chordJournal.map(\.date) }
    var summaryCSV: String {
        let dates = practiceDates.sorted()
        let activeDays = Set(dates.map { Calendar.current.startOfDay(for: $0) }).count
        let repeatPairs = takes.compactMap { current -> Int? in
            guard let previous = previous(for: current) else { return nil }
            return current.assessment.score - previous.assessment.score
        }
        let improved = repeatPairs.filter { $0 > 0 }.count
        let returned = dates.first.flatMap { first in dates.last.map { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: first), to: Calendar.current.startOfDay(for: $0)).day ?? 0 } } ?? 0
        let calendar = Calendar.current
        let firstDay = dates.first.map { calendar.startOfDay(for: $0) }
        let daysSinceStart = firstDay.map { calendar.dateComponents([.day], from: $0, to: calendar.startOfDay(for: .now)).day ?? 0 } ?? 0
        let secondWeek = firstDay.map { first in dates.contains { day in
            (7...13).contains(calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: day)).day ?? -1)
        } } ?? false
        return """
        metric,value
        lesson_takes,\(takes.count)
        chord_sessions,\(chordJournal.count)
        active_days,\(activeDays)
        returned_at_least_7_days_later,\(returned >= 7 ? 1 : 0)
        second_week_observation_complete,\(daysSinceStart >= 14 ? 1 : 0)
        practiced_in_days_7_through_13,\(secondWeek ? 1 : 0)
        same_tempo_comparisons,\(repeatPairs.count)
        improved_comparisons,\(improved)
        custom_teachers,\(personalTeachers.count)
        authored_courses,\(personalCourses.filter { $0.receivedFrom == nil }.count)
        received_courses,\(personalCourses.filter { $0.receivedFrom != nil }.count)
        received_courses_practiced,\(personalCourses.filter { course in course.receivedFrom != nil && (takes.contains { $0.courseID == course.id } || chordJournal.contains { $0.courseID == course.id }) }.count)
        completed_pack_exports,\(archive.exportedPacks ?? 0)
        received_practice_reports,\(archive.submissions?.count ?? 0)
        """ + "\n"
    }

    @discardableResult
    func save(_ take: PracticeTake) -> Bool {
        guard !take.events.isEmpty else { return false }
        if archive.takes.contains(where: { $0.id == take.id }) { return true }
        var next = archive
        next.takes.insert(take, at: 0)
        return persist(next)
    }

    @discardableResult
    func save(_ phrase: Lesson, audio: Data? = nil) -> Bool {
        var recordings: [String: Data] = [:]
        if let id = phrase.recordingID {
            if let audio { recordings[id] = audio }
            else if (try? recording(id)) == nil { return false }
        } else if audio != nil { return false }
        var next = archive
        next.phrases.insert(phrase, at: 0)
        return commit(next, recordings: recordings)
    }

    private func persist(_ next: Archive) -> Bool {
        guard readable else { storageError = true; return false }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(next).write(to: file, options: .atomic)
            archive = next
            return true
        } catch {
            storageError = true
            return false
        }
    }
}
