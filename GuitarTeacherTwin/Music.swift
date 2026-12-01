import Foundation

enum AppLanguage: String, CaseIterable, Identifiable {
    case english = "en", chinese = "zh-Hans", korean = "ko"

    var id: Self { self }
    var nativeName: String { self("English", "简体中文", "한국어") }
    var locale: Locale { Locale(identifier: rawValue) }
    var voiceCode: String { self("en-US", "zh-CN", "ko-KR") }
    var teacher: String { self("Jun Park", "朴俊", "박준") }

    func callAsFunction(_ english: String, _ chinese: String, _ korean: String) -> String {
        switch self {
        case .english: english
        case .chinese: chinese
        case .korean: korean
        }
    }

    func noteCount(_ n: Int) -> String { self("\(n) \(n == 1 ? "note" : "notes")", "\(n) 个音", "음표 \(n)개") }

}

struct Words: Codable, Hashable, Sendable {
    let en: String
    let zh: String
    let ko: String

    init(_ en: String, _ zh: String, _ ko: String) {
        self.en = en
        self.zh = zh
        self.ko = ko
    }

    func text(_ lang: AppLanguage) -> String { lang(en, zh, ko) }
}

nonisolated enum Guitar {
    static let strings = [40, 45, 50, 55, 59, 64]
    static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
    static func name(_ midi: Int) -> String { names[(midi % 12 + 12) % 12] + String(midi / 12 - 1) }
    static func frequency(_ midi: Double) -> Double { 440 * pow(2, (midi - 69) / 12) }
    static func midi(_ frequency: Double) -> Double { 69 + 12 * log2(frequency / 440) }

    static func position(_ midi: Int) -> (string: Int, fret: Int)? {
        guard let index = strings.lastIndex(where: { $0 <= midi }), midi - strings[index] <= 24 else { return nil }
        return (6 - index, midi - strings[index])
    }
}

enum Family: String, Codable, CaseIterable, Sendable {
    case warmup, scales, picking, personal

    func name(_ l: AppLanguage) -> String {
        switch self {
        case .warmup: l("Warm-up", "热身", "워밍업")
        case .scales: l("Scales", "音阶", "스케일")
        case .picking: l("Picking", "拨弦", "피킹")
        case .personal: l("My phrases", "我的乐句", "내 프레이즈")
        }
    }
}

nonisolated struct ScoreNote: Codable, Hashable, Sendable {
    var midi: Int
    var beat: Double
    var level: Double? = nil
}

struct Lesson: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let title: Words
    let instruction: Words
    let family: Family
    let bpm: Int
    let notes: [ScoreNote]
    var recordingID: String? = nil

    var lengthInBeats: Double { (notes.last?.beat ?? 0) + 1 }

    static let catalog: [Lesson] = [
        make("open", .warmup, 60, [40, 45, 50, 55, 59, 64],
             Words("Open-string warm-up", "空弦热身", "개방현 워밍업"),
             Words("Play each open string once, from the thickest string to the thinnest. Mute the previous string as you go.",
                   "从最粗的六弦到最细的一弦，每根空弦弹一次。换弦时轻轻止住上一根弦。", "가장 굵은 6번 줄부터 가장 얇은 1번 줄까지 개방현을 한 번씩 치세요. 다음 줄로 옮길 때 앞줄의 울림을 멈추세요.")),
        make("c-major", .scales, 72, [48, 50, 52, 53, 55, 57, 59, 60],
             Words("C major ascent", "C 大调上行", "C장조 오름 음계"),
             Words("Start with C on the third fret of string 5. Play the scale upwards with one note per beat.",
                   "从五弦三品的 C 开始，每拍一个音，逐级上行。", "5번 줄 3프렛의 C부터 한 박에 한 음씩 올라가세요.")),
        make("alternating-bass", .picking, 66, [40, 47, 40, 47, 40, 47],
             Words("Alternating bass", "交替低音", "교대 베이스"),
             Words("Alternate open low E with B on the second fret of string 5. Keep the volume of both notes even.",
                   "交替弹六弦空弦 E 和五弦二品 B，让两个音的力度保持均匀。", "6번 개방현 E와 5번 줄 2프렛 B를 번갈아 치세요. 두 음의 크기를 고르게 유지하세요.")),
        make("pentatonic", .scales, 70, [40, 43, 45, 47, 50, 52],
             Words("E minor pentatonic", "E 小调五声音阶", "E단조 펜타토닉"),
             Words("Climb from low E to the next E. Let each note speak clearly before changing strings.",
                   "从低音 E 弹到高八度的 E。每个音弹清楚，再换到下一根弦。", "낮은 E에서 한 옥타브 위의 E까지 올라가세요. 한 음씩 또렷하게 낸 뒤 줄을 바꾸세요.")),
        make("arpeggio", .picking, 68, [45, 52, 57, 60, 64, 60, 57, 52],
             Words("A minor arpeggio", "A 小调琶音", "A단조 아르페지오"),
             Words("Hold an A minor shape. Pick strings 5, 4, 3, 2, 1 and return to string 4, one note at a time.",
                   "按住 Am 和弦，依次拨五、四、三、二、一弦，再逐弦返回四弦。", "Am 코드를 잡고 5, 4, 3, 2, 1번 줄 순서로 친 뒤 4번 줄까지 한 음씩 돌아오세요.")),
        make("eighths", .picking, 76, [55, 55, 57, 59, 59, 57],
             Words("Eighth-note echoes", "八分音符回声", "8분음표 에코"),
             Words("Listen for the shorter gaps in the example. Pick the repeated G and B notes separately.",
                   "先听示范里较短的间隔。重复的 G 和 B 要分别重新拨弦。", "시범에서 짧아지는 간격을 들어 보세요. 반복되는 G와 B는 각각 다시 피킹하세요."),
             beats: [0, 1, 1.5, 2, 3, 3.5]),
        make("lantern-walk", .picking, 76, [48, 55, 57, 55, 52, 55, 50, 48],
             Words("Lantern walk", "灯下漫步", "등불 산책"),
             Words("An original two-bar study. Count the short offbeats aloud.", "一段原创的两小节练习。把短促的反拍也数出来。", "두 마디의 창작 연습곡이에요. 짧은 엇박도 소리 내어 세세요."),
             beats: [0, 1, 1.5, 2.5, 4, 5, 6, 7]),
        make("window-light", .picking, 64, [52, 55, 59, 55, 52, 57, 60, 57],
             Words("Window light", "窗边微光", "창가의 빛"),
             Words("Bring out the highest notes, B and C. Play the surrounding notes softly.", "突出最高的 B 和 C，其余音轻弹。", "가장 높은 B와 C를 강조하고 나머지는 가볍게 치세요."),
             levels: [0.17, 0.18, 0.39, 0.17, 0.17, 0.18, 0.4, 0.17]),
        make("paper-boats", .picking, 72, [45, 52, 57, 60, 59, 55, 52, 45],
             Words("Paper boats", "纸船", "종이배"),
             Words("Shape an original eight-note melody. Lean into C and let the last A settle.", "这段原创旋律有八个音。突出 C，最后的 A 轻轻收住。", "여덟 음으로 된 창작 선율이에요. C를 강조하고 마지막 A는 잔잔하게 마무리하세요."),
             levels: [0.24, 0.15, 0.18, 0.4, 0.25, 0.17, 0.15, 0.16]),
        make("echo-steps", .scales, 64, [55,57,59,57,55],
             Words("The returning step", "回到起点", "돌아오는 발걸음"),
             Words("Listen once. Hum the answer, then copy the five-note phrase on your guitar.", "先听一遍，哼出旋律，再用吉他模仿这五个音。", "한 번 듣고 흥얼거린 다음 다섯 음을 기타로 따라 연주하세요.")),
        make("echo-leaps", .picking, 72, [50,54,57,55,52,50],
             Words("Across the strings", "跨弦问答", "줄을 건너서"),
             Words("Listen for the size of each leap. Sing the phrase before finding the frets.", "留意每次跳进的距离。先唱一遍，再在指板上找音。", "도약의 크기를 들으세요. 먼저 노래한 뒤 지판에서 음을 찾아보세요.")),
        make("echo-answer", .picking, 76, [57,60,59,57,55,57],
             Words("An answering voice", "旋律的回答", "응답하는 선율"),
             Words("Copy the short call and its answer. Keep the opening pitch in your ear.", "模仿短句和它的回答，把起音记在心里。", "짧은 선율과 그 응답을 따라 하세요. 시작 음을 기억하세요."), beats: [0,1,2,3.5,4.5,5.5])
    ]

    private static func make(_ id: String, _ family: Family, _ bpm: Int, _ pitches: [Int],
                             _ title: Words, _ instruction: Words, beats: [Double]? = nil, levels: [Double]? = nil) -> Lesson {
        let notes = pitches.enumerated().map { ScoreNote(midi: $0.element, beat: beats?[$0.offset] ?? Double($0.offset), level: levels?[$0.offset]) }
        return Lesson(id: id, title: title, instruction: instruction, family: family, bpm: bpm, notes: notes)
    }

    static func captured(name: String, events: [Pluck], bpm: Int = 60, cue: String = "") -> Lesson? {
        guard (2...32).contains(events.count), !name.isEmpty, name.count <= 100,
              (40...160).contains(bpm), cue.count <= 400,
              let start = events.first?.time, events.allSatisfy({ $0.time.isFinite && $0.pitch.isFinite && (36...88).contains($0.note) }),
              zip(events, events.dropFirst()).allSatisfy({ $0.time < $1.time }) else { return nil }
        return Lesson(id: UUID().uuidString, title: Words(name, name, name),
                      instruction: cue.isEmpty ? Words("Follow the pitches and spacing of the recorded phrase.", "跟随示范乐句的音高和音与音之间的间隔。", "녹음한 프레이즈의 음높이와 음 사이 간격을 따라 연주하세요.") : Words(cue, cue, cue),
                      family: .personal, bpm: bpm, notes: events.map {
                          ScoreNote(midi: $0.note, beat: ($0.time - start) * Double(bpm) / 60, level: $0.level)
                      })
    }
}

nonisolated struct Pluck: Codable, Hashable, Sendable {
    let pitch: Double       // Fractional MIDI preserves intonation.
    let time: Double        // Seconds on the input stream's sample clock.
    var level: Double? = nil
    var note: Int { Int(pitch.rounded()) }
}

nonisolated struct NoteReview: Identifiable {
    let id: Int
    let target: ScoreNote
    let played: Pluck?
    let timingError: Double?
    let timingWindow: Double

    var cents: Int? { played.map { Int((($0.pitch - Double(target.midi)) * 100).rounded()) } }
    var pitchOK: Bool { cents.map { abs($0) <= 35 } ?? false }
    var timeOK: Bool { timingError.map { abs($0) <= timingWindow } ?? false }
}

nonisolated struct Assessment {
    let rows: [NoteReview]
    let extras: Int

    init(target: [ScoreNote], played: [Pluck], bpm: Int) {
        guard !target.isEmpty else { rows = []; extras = played.count; return }
        let beat = 60 / Double(max(1, bpm))
        let first = played.first?.time ?? 0
        let shift = (played.first?.note ?? target[0].midi) - target[0].midi
        let transposed = shift != 0 && target.count == played.count &&
            zip(target, played).allSatisfy { note, hit in hit.note - note.midi == shift }
        var best = transposed ? Match(indices: target.indices.map { Optional($0) }, extras: 0, cost: 0, origin: first)
                              : Self.align(target, played, beat: beat, origin: first)
        // A pickup or missing opening can move the time origin. A uniformly transposed melody keeps its first beat.
        if !transposed, shift != 0, let opening = played.first {
            let lateStarts = target.dropFirst().prefix(2).filter { $0.midi == opening.note }
                .map { opening.time - $0.beat * beat }
            let pickups = played.dropFirst().prefix(2).filter { $0.note == target[0].midi }.map(\.time)
            for candidate in lateStarts + pickups {
                let match = Self.align(target, played, beat: beat, origin: candidate)
                if match.cost + 0.35 < best.cost { best = match }
            }
        }
        extras = best.extras
        rows = target.indices.map { i in
            let hit = best.indices[i].map { played[$0] }
            return NoteReview(id: i, target: target[i], played: hit,
                              timingError: i == 0 ? nil : hit.map { $0.time - best.origin - target[i].beat * beat },
                              timingWindow: max(0.085, beat * 0.18))
        }
    }

    private struct Match {
        let indices: [Int?]
        let extras: Int
        let cost: Double
        let origin: Double
    }

    private static func align(_ target: [ScoreNote], _ played: [Pluck], beat: Double, origin: Double) -> Match {
        let times = played.map { $0.time - origin }
        let n = target.count, m = played.count
        let width = m + 1
        var cost = Array(repeating: 0.0, count: (n + 1) * width)
        var path = Array(repeating: UInt8(0), count: cost.count)
        for i in 0...n { cost[i * width] = Double(i); path[i * width] = 1 }
        for j in 0...m { cost[j] = Double(j) * 0.85; path[j] = 2 }
        if m > 0 {
            for i in 1...n {
                for j in 1...m {
                    let index = i * width + j
                    let distance = abs(played[j - 1].pitch - Double(target[i - 1].midi))
                    let offset = times[j - 1] / beat - target[i - 1].beat
                    let neighbor = offset < 0 ? max(0, i - 2) : min(n - 1, i)
                    let gap = neighbor == i - 1 ? 1 : abs(target[neighbor].beat - target[i - 1].beat)
                    let timingPenalty = min(2.1, abs(offset) * 1.35 / max(0.25, gap))
                    let paired = cost[index - width - 1] + min(1.15, distance * 0.35) + timingPenalty
                    let skipped = cost[index - width] + 1
                    let added = cost[index - 1] + 0.85
                    if paired <= min(skipped, added) { cost[index] = paired; path[index] = 0 }
                    else if skipped <= added { cost[index] = skipped; path[index] = 1 }
                    else { cost[index] = added; path[index] = 2 }
                }
            }
        }
        var matches = [Int?](repeating: nil, count: n)
        var i = n, j = m, extra = 0
        while i > 0 || j > 0 {
            switch path[i * width + j] {
            case 0: matches[i - 1] = j - 1; i -= 1; j -= 1
            case 1: i -= 1
            default: extra += 1; j -= 1
            }
        }
        return Match(indices: matches, extras: extra, cost: cost[n * width + m], origin: origin)
    }

    var pitchScore: Int {
        Int((100 * Double(rows.filter(\.pitchOK).count) / Double(max(1, rows.count + extras))).rounded())
    }
    var rhythmScore: Int? {
        guard rows.count > 1 else { return nil }
        return Int((100 * Double(rows.dropFirst().filter(\.timeOK).count) / Double(rows.count - 1 + extras)).rounded())
    }
    var score: Int { (pitchScore + (rhythmScore ?? pitchScore)) / 2 }
}

struct PracticeTake: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    let lesson: Lesson
    let bpm: Int
    let events: [Pluck]
    var teacher: TwinTeacher? = nil
    var courseID: String? = nil
    var parentLessonID: String? = nil
    var assignmentNote: String? = nil
    var practiceStyle: PracticeStyle? = nil
    var usedNoteHint: Bool? = nil
    var goalAtPractice: Int? = nil
    var instructor: TwinTeacher { teacher ?? .jun }
    var assessment: Assessment { Assessment(target: lesson.notes, played: events, bpm: bpm) }
}
