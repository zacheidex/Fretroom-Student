import Foundation
import CoreTransferable
import UniformTypeIdentifiers

extension UTType {
    nonisolated static let fretroomReview = UTType(exportedAs: "com.taozhi.fretroom.review", conformingTo: .json)
}

/// A student-chosen submission. A receipt can travel between devices without an account or raw audio.
struct PracticeReturn: Codable, Hashable, Identifiable {
    var version = 1
    let id: UUID
    let courseID: String
    let lessonID: String
    let scoreSignature: String
    let title: Words
    let learner: String
    let date: Double  // Seconds since 1970, shared with the browser classroom.
    let bpm: Int
    let pitch: Int
    let rhythm: Int?
    let advice: Words
    var intervalAccuracy: Int? = nil
    var targetPercent: Int? = nil
    var goalMet: Bool? = nil
    var usedNoteHint: Bool? = nil

    init?(take: PracticeTake, course: TwinCourse, learner: String) {
        let name = learner.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= 48, take.courseID == course.id, !take.events.isEmpty else { return nil }
        let a = take.assessment
        id = take.id; courseID = course.receivedFrom ?? course.id; lessonID = take.lesson.id; title = take.lesson.title
        scoreSignature = take.lesson.notes.map { "\($0.midi)@\(Int(($0.beat * 1000).rounded()))" }.joined(separator: ",")
        self.learner = name; date = take.date.timeIntervalSince1970; bpm = take.bpm; pitch = a.pitchScore; rhythm = a.rhythmScore
        advice = Words(take.instructor.advice(a, .english), take.instructor.advice(a, .chinese), take.instructor.advice(a, .korean))
        intervalAccuracy = take.instructor.focus == .ear ? a.intervalScore : nil
        targetPercent = take.goalAtPractice
        goalMet = targetPercent.map { StudioLibrary.meetsGoal(a, lesson: take.lesson, teacher: take.instructor, target: $0) }
        usedNoteHint = take.usedNoteHint
    }

    static func read(_ data: Data) throws -> Self {
        guard data.count <= 16_384 else { throw CoursePack.Problem.invalid }
        let r = try JSONDecoder().decode(Self.self, from: data)
        guard r.version == 1, !r.courseID.isEmpty, r.courseID.utf8.count <= 120, !r.lessonID.isEmpty, r.lessonID.utf8.count <= 150,
              !r.scoreSignature.isEmpty, r.scoreSignature.count <= 1200,
              !r.learner.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, r.learner.count <= 48,
              r.date.isFinite, (0...4102444800).contains(r.date), (40...160).contains(r.bpm),
              (0...100).contains(r.pitch), r.rhythm.map({ (0...100).contains($0) }) ?? true,
              r.intervalAccuracy.map({ (0...100).contains($0) }) ?? true, r.targetPercent.map({ (65...100).contains($0) }) ?? true,
              [r.title.en,r.title.zh,r.title.ko].allSatisfy({ !$0.isEmpty && $0.count <= 120 }),
              [r.advice.en,r.advice.zh,r.advice.ko].allSatisfy({ $0.count <= 1000 })
        else { throw CoursePack.Problem.invalid }
        return r
    }
}

nonisolated struct SharedReturn: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .fretroomReview) { (item: Self) in item.data }
            .suggestedFileName("Fretroom-review.fretreview")
    }
}
