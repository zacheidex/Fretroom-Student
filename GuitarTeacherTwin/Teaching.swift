import Foundation

enum TeachingFocus: String, CaseIterable, Codable, Sendable {
    case pitch, rhythm, expression, ear

    func title(_ l: AppLanguage) -> String {
        switch self {
        case .pitch: l("Pitch & clarity", "音准与清晰度", "음정과 선명도")
        case .rhythm: l("Rhythm & groove", "节奏与律动", "리듬과 그루브")
        case .expression: l("Touch & phrasing", "力度与乐句", "터치와 프레이징")
        case .ear: l("Melody by ear", "听奏与音程", "귀로 듣는 선율")
        }
    }

    var symbol: String {
        switch self { case .pitch: "tuningfork"; case .rhythm: "metronome"; case .expression: "waveform.path"; case .ear: "ear" }
    }
}

struct TwinTeacher: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: Words
    var focus: TeachingFocus
    var cue: Words
    var retryPercent: Int

    static let jun = TwinTeacher(id: "jun", name: Words("Jun Park", "朴俊", "박준"), focus: .pitch,
        cue: Words("Find the note, let it ring, then connect it to the next.", "先把一个音弹清楚，听它响起来，再连到下一个。", "먼저 한 음을 또렷하게 낸 뒤 다음 음과 이어 보세요."), retryPercent: 85)
    static let maya = TwinTeacher(id: "maya", name: Words("Maya Reyes", "玛雅·雷耶斯", "마야 레예스"), focus: .rhythm,
        cue: Words("Count out loud through the space between attacks.", "把两次拨弦之间的拍子也数出来。", "줄을 튕기는 사이에도 소리 내어 박을 세세요."), retryPercent: 75)
    static let theo = TwinTeacher(id: "theo", name: Words("Theo Brooks", "西奥·布鲁克斯", "테오 브룩스"), focus: .expression,
        cue: Words("Bring the melody forward and keep the answering notes light.", "突出旋律音，让回应它的音轻一点。", "멜로디를 살리고 이어지는 음은 가볍게 연주하세요."), retryPercent: 90)
    static let sora = TwinTeacher(id: "sora", name: Words("Sora Han", "韩素拉", "한소라"), focus: .ear,
        cue: Words("Sing the distance between the notes before you reach for a fret.", "先唱出两个音之间的距离，再去找品位。", "프렛을 찾기 전에 두 음 사이의 거리를 먼저 노래해 보세요."), retryPercent: 80)
    static let faculty = [jun, maya, theo, sora]

    var portrait: String? {
        switch id { case "jun": "TeacherPortrait"; case "maya": "MayaPortrait"; case "theo": "TheoPortrait"; case "sora": "SoraPortrait"; default: nil }
    }

    func slowerTempo(_ bpm: Int) -> Int { max(40, Int((Double(bpm * retryPercent) / 100).rounded())) }

    func followUp(on take: PracticeTake, after previous: PracticeTake, _ l: AppLanguage) -> String? {
        guard take.bpm == previous.bpm, let earlier = priority(in: previous.assessment),
              let now = take.assessment.rows.first(where: { $0.id == earlier.id }) else { return nil }
        let n = now.id + 1
        if focus == .ear, let old = previous.assessment.intervals.first(where: { $0.mismatch }), old.row.id == now.id,
           let current = take.assessment.intervals.first(where: { $0.row.id == now.id }), current.heard != nil {
            return current.mismatch
                ? l("The move into note \(n) still needs work. Hum just those two notes.", "到第 \(n) 音的距离仍需调整。先只哼这两个音。", "\(n)번째 음으로 가는 음정을 다시 들어 보세요. 그 두 음만 흥얼거려 보세요.")
                : l("You corrected the interval into note \(n).", "你弹准了上次通往第 \(n) 音的音程。", "\(n)번째 음으로 가는 음정을 이번에 바로잡았어요.")
        }
        if focus == .expression, let old = AccentDifference.strongest(in: previous.assessment), old.row.id == now.id {
            guard let change = AccentDifference.deviations(in: take.assessment).first(where: { $0.row.id == now.id }) else { return nil }
            return abs(change.decibels) < 4
                ? l("The accent on note \(n) now follows the example.", "这次第 \(n) 音的重音已经接近示范。", "이번에는 \(n)번째 음의 강세가 시범에 가까워졌어요.")
                : l("Note \(n) still has a different accent. Compare it with the notes either side.", "第 \(n) 音的力度和上次一样仍偏离示范。对比它前后的两个音。", "\(n)번째 음의 강세가 여전히 달라요. 앞뒤 음과 비교해 보세요.")
        }
        if !earlier.timeOK && (focus == .rhythm || earlier.pitchOK), now.timingError != nil {
            return now.timeOK
                ? l("Note \(n) landed on time this time.", "上次偏拍的第 \(n) 音，这次弹准了。", "지난번 박자가 어긋났던 \(n)번째 음이 이번에는 맞았어요.")
                : l("Note \(n) was off the beat in both takes.", "连续两次练习中，第 \(n) 音的落点都偏离了节拍。", "두 번 모두 \(n)번째 음의 박자가 어긋났어요.")
        }
        guard !earlier.pitchOK else { return nil }
        return now.pitchOK
            ? l("You corrected note \(n) from the last take.", "上次有问题的第 \(n) 音，这次弹对了。", "지난 연습에서 틀린 \(n)번째 음을 이번에 바로잡았어요.")
            : l("Note \(n) needs another pass. It also missed the target last time.", "上次和这次的第 \(n) 音都没对准，可以单独练它。", "지난번에 이어 \(n)번째 음이 달랐어요. 이 부분을 따로 연습하세요.")
    }

    func priority(in review: Assessment) -> NoteReview? {
        let pitch = review.rows.first { $0.played != nil && !$0.pitchOK } ?? review.rows.first { $0.played == nil }
        let timing = review.rows.filter { $0.timingError != nil && !$0.timeOK }
        switch focus {
        case .pitch: return pitch ?? timing.first
        case .rhythm: return timing.max { abs($0.timingError ?? 0) < abs($1.timingError ?? 0) } ?? pitch
        case .expression: return AccentDifference.strongest(in: review)?.row ?? pitch ?? timing.first
        case .ear: return review.intervals.first { $0.mismatch }?.row ?? pitch ?? timing.first
        }
    }

    func advice(_ review: Assessment, _ l: AppLanguage) -> String {
        if focus == .ear {
            if let move = review.intervals.first(where: { $0.mismatch }), let heard = move.heard {
                let n = move.row.id
                return l("From note \(n) to \(n + 1), the example goes \(MelodicInterval.direction(move.expected, l)). You played \(MelodicInterval.direction(heard, l)). Sing the pair, then play it back.",
                         "第 \(n) 到第 \(n + 1) 音，示范\(MelodicInterval.direction(move.expected, l))，你弹成了\(MelodicInterval.direction(heard, l))。先唱这两个音，再用吉他回答。",
                         "\(n)번째에서 \(n + 1)번째 음으로 시범은 \(MelodicInterval.direction(move.expected, l)), 연주는 \(MelodicInterval.direction(heard, l))였어요. 두 음을 노래한 뒤 연주하세요.")
            }
            if review.intervalScore == 100, let first = review.rows.first, let hit = first.played, hit.note != first.target.midi {
                let anchor = Guitar.name(first.target.midi)
                return l("The intervals match. Start on \(anchor) to place that melody in the same key.", "相邻音程都对了。请从 \(anchor) 起音，把旋律移回示范的调。", "음정 간격이 모두 맞아요. \(anchor)에서 시작해 시범과 같은 조로 연주하세요.")
            }
        }
        if focus == .rhythm, let row = priority(in: review), !row.timeOK, let timing = Coach.timingLabel(row, l) {
            let n = row.id + 1
            return l("Note \(n) was \(timing). Count the beat before it, then loop the two attacks together.",
                     "第 \(n) 个音\(timing)。数出它前面的一拍，再把这两次拨弦连起来循环练。",
                     "\(n)번째 음은 ‘\(timing)’이었어요. 바로 앞 박을 세고 두 음을 이어 반복하세요.")
        }
        if focus == .expression, let change = AccentDifference.strongest(in: review) {
            let n = change.row.id + 1
            return change.decibels > 0 ?
                l("Note \(n) stands out more than in the demonstration. Use a lighter attack there and listen to the balance of the phrase.", "第 \(n) 个音比示范更突出。请轻一点拨这个音，听它和前后音的力度关系。", "\(n)번째 음이 시범보다 두드러져요. 그 음을 가볍게 치고 앞뒤 음과의 균형을 들어 보세요.") :
                l("The example leans on note \(n). Give that note a little more weight, then let the next note recede.", "示范强调了第 \(n) 个音。把这一下弹重一些，让下一个音轻轻接上。", "시범에서는 \(n)번째 음을 강조해요. 그 음에 힘을 조금 더 주고 다음 음은 가볍게 이어 보세요.")
        }
        return Coach.advice(review, l)
    }
}

struct MelodicInterval {
    let row: NoteReview
    let expected: Int
    let heard: Int?
    var mismatch: Bool { heard.map { $0 != expected } ?? false }

    static func direction(_ n: Int, _ l: AppLanguage) -> String {
        if n == 0 { return l("to the same pitch", "保持同音", "같은 음") }
        let d = abs(n)
        if n > 0 { return l("up \(d) \(d == 1 ? "semitone" : "semitones")", "上行 \(d) 个半音", "반음 \(d)개 위") }
        return l("down \(d) \(d == 1 ? "semitone" : "semitones")", "下行 \(d) 个半音", "반음 \(d)개 아래")
    }
}

extension Assessment {
    var intervals: [MelodicInterval] {
        zip(rows, rows.dropFirst()).map { left, right in
            let distance = left.played.flatMap { first in right.played.map { $0.note - first.note } }
            return MelodicInterval(row: right, expected: right.target.midi - left.target.midi, heard: distance)
        }
    }
    var intervalScore: Int? {
        let pairs = intervals
        guard !pairs.isEmpty else { return nil }
        return Int((100 * Double(pairs.filter { $0.heard == $0.expected }.count) / Double(pairs.count + extras)).rounded())
    }
}

enum PracticeStyle: String, Codable, CaseIterable {
    case guided, echo
    func title(_ l: AppLanguage) -> String {
        self == .guided ? l("Follow the notes", "看谱跟练", "음표 보고 연주") : l("Listen & echo", "先听再弹", "듣고 따라 연주")
    }
}

struct AccentDifference {
    let row: NoteReview
    let decibels: Double

    static func deviations(in assessment: Assessment) -> [Self] {
        let pairs: [(NoteReview, Double)] = assessment.rows.compactMap { row in
            guard row.pitchOK, let reference = row.target.level, let played = row.played?.level,
                  reference > 0, played > 0 else { return nil }
            return (row, 20 * log10(played / reference))
        }
        guard pairs.count >= 3 else { return [] }
        let sorted = pairs.map(\.1).sorted()
        let center = (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
        return pairs.map { Self(row: $0.0, decibels: $0.1 - center) }
    }
    static func strongest(in assessment: Assessment) -> Self? {
        deviations(in: assessment).filter { abs($0.decibels) >= 4 }.max { abs($0.decibels) < abs($1.decibels) }
    }
}

struct TwinCourse: Codable, Hashable, Identifiable {
    var id: String
    var title: Words
    var teacher: TwinTeacher
    var lessons: [Lesson]
    var receivedFrom: String?
    var chordSequence: [OpenChord]? = nil
    var assignmentNote: String? = nil
    var practiceStyle: PracticeStyle? = nil
    var masteryTarget: Int? = nil
    var goal: Int { masteryTarget ?? 82 }

    static let paths: [TwinCourse] = [
        TwinCourse(id: "first-steps", title: Words("Acoustic foundations", "原声吉他入门", "어쿠스틱 기초"), teacher: .jun,
                   lessons: [Lesson.catalog[0], Lesson.catalog[1], Lesson.catalog[3]]),
        TwinCourse(id: "in-the-pocket", title: Words("In the pocket", "拨弦律动", "그루브 만들기"), teacher: .maya,
                   lessons: [Lesson.catalog[2], Lesson.catalog[5], Lesson.catalog[6]], chordSequence: [.C, .G, .Am, .Em]),
        TwinCourse(id: "fingerstyle", title: Words("The fingerstyle sketchbook", "指弹手记", "핑거스타일 스케치북"), teacher: .theo,
                   lessons: [Lesson.catalog[4], Lesson.catalog[7], Lesson.catalog[8]]),
        TwinCourse(id: "melody-by-ear", title: Words("Echoes by ear", "听见再弹", "귀로 익히는 메아리"), teacher: .sora,
                   lessons: Array(Lesson.catalog[9...11]), practiceStyle: .echo)
    ]
}

struct CoursePack: Codable {
    var version = 1
    var courseID: String
    var title: Words
    var teacher: TwinTeacher
    var lessons: [Lesson]

    var chordSequence: [OpenChord]?
    var assignmentNote: String?
    var practiceStyle: PracticeStyle?
    var masteryTarget: Int?
    var recordings: [String: Data]?

    init(course: TwinCourse, teacher: TwinTeacher) {
        chordSequence = course.chordSequence
        assignmentNote = course.assignmentNote
        practiceStyle = course.practiceStyle
        masteryTarget = course.masteryTarget
        if practiceStyle == .echo || (masteryTarget ?? 82) != 82 || teacher.focus == .ear || course.lessons.contains(where: { $0.recordingID != nil }) { version = 2 }
        courseID = course.receivedFrom ?? course.id
        title = course.title
        self.teacher = teacher
        lessons = course.lessons
    }

    enum Problem: Error { case invalid }
    static let byteLimit = 24 * 1024 * 1024

    static func data(from url: URL, limit: Int = byteLimit) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: limit + 1), !data.isEmpty, data.count <= limit else { throw Problem.invalid }
        return data
    }

    static func read(_ data: Data) throws -> Self {
        guard data.count <= byteLimit else { throw Problem.invalid }
        let pack = try JSONDecoder().decode(Self.self, from: data)
        func wordsOK(_ words: Words, limit: Int, allowEmpty: Bool = false) -> Bool {
            [words.en, words.zh, words.ko].allSatisfy { $0.count <= limit && (allowEmpty || !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
        }
        func idOK(_ id: String) -> Bool {
            !id.isEmpty && id.utf8.count <= 120 && id.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.")).contains($0) }
        }
        let recordings = pack.recordings ?? [:]
        guard [1,2].contains(pack.version), (65...100).contains(pack.masteryTarget ?? 82),
              Set(pack.lessons.compactMap(\.recordingID)) == Set(recordings.keys),
              recordings.count <= 32, recordings.allSatisfy({ DemoRecording.matches(id: $0.key, data: $0.value) }),
              !recordings.isEmpty || data.count <= 512 * 1024,
              (pack.assignmentNote?.count ?? 0) <= 500, pack.chordSequence.map({ (2...16).contains($0.count) }) ?? true, idOK(pack.courseID), idOK(pack.teacher.id),
              wordsOK(pack.title, limit: 100), wordsOK(pack.teacher.name, limit: 80),
              wordsOK(pack.teacher.cue, limit: 400, allowEmpty: true), (55...95).contains(pack.teacher.retryPercent),
              (1...32).contains(pack.lessons.count), Set(pack.lessons.map(\.id)).count == pack.lessons.count else { throw Problem.invalid }
        for lesson in pack.lessons {
            guard idOK(lesson.id), wordsOK(lesson.title, limit: 100), wordsOK(lesson.instruction, limit: 600, allowEmpty: true),
                  (40...160).contains(lesson.bpm), (2...64).contains(lesson.notes.count), lesson.notes.first?.beat == 0,
                  lesson.lengthInBeats * 60 / Double(lesson.bpm) <= 95 else { throw Problem.invalid }
            var previous = -1.0
            for n in lesson.notes {
                guard (36...88).contains(n.midi), n.beat.isFinite, n.beat > previous,
                      n.level.map({ $0.isFinite && $0 > 0 && $0 <= 4 }) ?? true else { throw Problem.invalid }
                previous = n.beat
            }
        }
        return pack
    }
}

extension Lesson {
    func excerpt(around index: Int) -> (lesson: Lesson, range: ClosedRange<Int>)? {
        guard notes.count > 3, notes.indices.contains(index) else { return nil }
        let start = min(max(0, index - 1), notes.count - 3)
        let range = start...(start + 2)
        let shift = notes[start].beat
        let excerpt = notes[range].map { ScoreNote(midi: $0.midi, beat: $0.beat - shift, level: $0.level) }
        let numbers = "\(start + 1)–\(start + 3)"
        return (Lesson(id: id + ".drill.\(start)", title: Words(title.en + " · " + numbers, title.zh + " · " + numbers, title.ko + " · " + numbers),
                       instruction: instruction, family: family, bpm: bpm, notes: excerpt), range)
    }
}

extension PracticeTake {
    func practiceReport(_ l: AppLanguage) -> String {
        let a = assessment
        let heading = l("Practice review", "练习讲评", "연습 피드백")
        var lines = [
            "Fretroom · " + heading, lesson.title.text(l) + " · " + instructor.name.text(l),
            date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(l.locale)) + " · \(bpm) BPM",
            l("Pitch accuracy", "音高准确率", "음정 정확도") + " \(a.pitchScore)%"
        ]
        if let rhythm = a.rhythmScore { lines.append(l("Rhythm accuracy", "节奏准确率", "박자 정확도") + " \(rhythm)%") }
        if instructor.focus == .ear, let intervals = a.intervalScore { lines.append(l("Intervals matched", "音程正确率", "음정 간격 일치") + " \(intervals)%") }
        if let goalAtPractice {
            let met = StudioLibrary.meetsGoal(a, lesson: lesson, teacher: instructor, target: goalAtPractice)
            lines.append(l("Course goal", "课程目标", "코스 목표") + " \(goalAtPractice)% · " + (met ? l("Reached", "已达标", "달성") : l("Keep practicing", "继续练习", "계속 연습")))
        }
        if let usedNoteHint { lines.append(usedNoteHint ? l("Note hint used", "已查看音符提示", "음표 힌트 사용") : l("No note hint used", "未查看音符提示", "음표 힌트 미사용")) }
        if let assignmentNote { lines.append(assignmentNote) }
        lines.append(instructor.advice(a, l))
        for row in a.rows where !row.pitchOK || (!row.timeOK && row.timingError != nil) {
            let detail = [Coach.pitchLabel(row, l), Coach.timingLabel(row, l)].compactMap { $0 }.joined(separator: " · ")
            lines.append("\(row.id + 1). " + Guitar.name(row.target.midi) + " · " + detail)
        }
        return lines.joined(separator: "\n")
    }
}
