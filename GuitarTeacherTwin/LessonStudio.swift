import SwiftUI
import UniformTypeIdentifiers

struct LessonStudio: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioAudio.self) private var audio
    @Environment(StudioLibrary.self) private var store
    @AppStorage("studio.spokenReviews") private var spoken = false
    let fullLesson: Lesson
    let course: TwinCourse?
    let teacher: TwinTeacher
    @State private var lesson: Lesson
    @State private var bpm: Int
    @State private var report: PracticeTake?
    @State private var events: [Pluck] = []
    @State private var firstWall: Date?
    @State private var latest: NoteReview?
    @State private var importing = false
    @State private var sampleReview = false
    @State private var selectedNote = 0
    @State private var revealed = false
    @State private var usedHint = false
    @State private var originalPlaying = false
    private var echo: Bool { course?.practiceStyle == .echo }

    init(lesson: Lesson, previous: PracticeTake? = nil, course: TwinCourse? = nil, teacher: TwinTeacher = .jun) {
        self.course = course
        self.teacher = previous?.instructor ?? teacher
        fullLesson = lesson
        _lesson = State(initialValue: previous?.lesson ?? lesson)
        _bpm = State(initialValue: previous?.bpm ?? lesson.bpm)
        _report = State(initialValue: previous)
    }

    var body: some View {
        SheetCanvas {
            SheetHeader(section: report == nil ? l("Practice session", "跟练课堂", "연습 세션") :
                        sampleReview ? l("Sample review", "示例讲评", "샘플 피드백") : l("Take review", "练习讲评", "연습 피드백"))
            if let report {
                ReviewView(take: report, isSample: sampleReview, retry: { tempo in
                    prepare(lesson, tempo: tempo)
                }, drill: { excerpt in prepare(excerpt, tempo: teacher.slowerTempo(report.bpm)) })
            } else { practice }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            switch result {
            case .success(let url): audio.analyze(url) { finish($0) }
            case .failure(let error):
                if (error as NSError).code != NSUserCancelledError { audio.issue = .file }
            }
        }
        .task(id: firstWall) {
            guard let firstWall else { return }
            let duration = (lesson.lengthInBeats + 0.4) * 60 / Double(bpm)
            do { try await Task.sleep(for: .seconds(max(0, duration + firstWall.timeIntervalSinceNow))) }
            catch { return }
            if audio.mode == .listening { finish(events) }
        }
        .onDisappear { audio.stop() }
    }

    @ViewBuilder private var practice: some View {
        VStack(alignment: .leading, spacing: 7) {
            Kicker(text: teacher.name.text(l) + "  ·  " + teacher.focus.title(l)).foregroundStyle(Ink.clay)
            Text(lesson.title.text(l)).font(.editorial(35)).tracking(-1.2)
            Text(lesson.instruction.text(l)).font(.subheadline).foregroundStyle(Ink.muted).fixedSize(horizontal: false, vertical: true)
            if let note = course?.assignmentNote { Label(note, systemImage: "text.bubble").font(.footnote).foregroundStyle(Ink.forest) }
        }
        if lesson.id != fullLesson.id {
            Button(l("Return to full lesson", "返回完整课节", "전체 레슨으로 돌아가기")) { prepare(fullLesson, tempo: fullLesson.bpm) }
                .buttonStyle(.plain).font(.footnote.weight(.medium))
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Kicker(text: l("Target notes", "目标音符", "목표 음표"))
                Spacer()
                Text(l.noteCount(lesson.notes.count)).font(.caption).foregroundStyle(Ink.muted)
            }
            if echo {
                HStack {
                    Label(PracticeStyle.echo.title(l), systemImage: "ear").font(.subheadline.weight(.semibold))
                    Spacer()
                    Button(revealed ? l("Hide notes", "收起音符", "음표 숨기기") : l("Reveal notes", "查看音符提示", "음표 힌트 보기")) {
                        revealed.toggle()
                        if revealed { usedHint = true }
                    }.buttonStyle(.bordered).accessibilityIdentifier("noteHint")
                }
                if !revealed { Text(l("Hear the example, hum it once, then play it from memory.", "先听示范，哼一遍，再凭记忆弹出来。", "시범을 듣고 한 번 흥얼거린 뒤 기억해서 연주하세요.")).font(.footnote).foregroundStyle(Ink.muted) }
            }
            if !echo || revealed {
                NoteStrip(notes: lesson.notes, highlight: audio.isInput ? nextIndex : selectedNote, select: audio.isInput ? nil : { index in
                selectedNote = index
                originalPlaying = false
                audio.play(.phrase([Pluck(pitch: Double(lesson.notes[index].midi), time: 0)]))
                }).disabled(audio.mode == .analyzing)
                if !audio.isInput {
                    Text(Guitar.name(lesson.notes[selectedNote].midi) + "  ·  " + Coach.fingering(lesson.notes[selectedNote].midi, l))
                        .font(.footnote).foregroundStyle(Ink.muted)
                }
            }
        }
        if audio.isInput {
            Panel(tint: Ink.sage.opacity(0.65)) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(audio.mode == .requesting ? l("Opening microphone", "正在打开麦克风", "마이크 여는 중") :
                                l("\(teacher.name.text(l)) is listening", "\(teacher.name.text(l))正在听", "\(teacher.name.text(l)) 선생님이 듣고 있어요"), systemImage: "waveform")
                            .font(.headline)
                        Spacer()
                        InputMeter()
                    }
                    if echo && !revealed && !events.isEmpty {
                        Text(l("Heard \(events.count) notes", "已听到 \(events.count) 个音", "\(events.count)개 음을 들었어요")).font(.subheadline)
                    } else if let latest {
                        let target = Guitar.name(latest.target.midi)
                        let timing = Coach.timingLabel(latest, l)
                        Text("\(target)  ·  \(Coach.pitchLabel(latest, l))" + (timing.map { "  ·  " + $0 } ?? ""))
                            .font(.subheadline.weight(.semibold)).foregroundStyle(latest.pitchOK ? Ink.forest : Ink.clay)
                        if let nextIndex {
                            Text(l("Next", "接下来", "다음 음") + "  " + Guitar.name(lesson.notes[nextIndex].midi) + "  ·  " + Coach.fingering(lesson.notes[nextIndex].midi, l))
                                .font(.footnote).foregroundStyle(Ink.muted)
                        }
                    } else {
                        Text(l("Play the first note when ready. It sets the first beat.", "准备好就弹第一个音，它会定下第一拍。", "준비되면 첫 음을 연주하세요. 그 음이 첫 박의 기준이 돼요.")).font(.subheadline)
                    }
                    if let firstWall { BeatLights(bpm: bpm, origin: firstWall) }
                }
            }
            StudioButton(title: audio.mode == .requesting ? l("Cancel", "取消", "취소") : l("Finish take", "结束并讲评", "연습 마치기"), icon: "stop.fill") {
                if audio.mode == .requesting { audio.stop() } else { finish(events) }
            }.accessibilityIdentifier("finishTake")
        } else {
            if firstWall != nil && !events.isEmpty {
                StudioButton(title: l("Review the notes so far", "讲评已弹的部分", "지금까지 연주한 부분 평가"), icon: "waveform", filled: false) { finish(events) }
            }
            TempoControl(bpm: $bpm, range: 40...160).disabled(audio.mode == .analyzing)
            HStack(spacing: 9) {
                StudioButton(title: audio.isOutput && !originalPlaying ? l("Stop example", "停止示范", "시범 정지") : (lesson.id == fullLesson.id ? l("Hear example", "听示范", "시범 듣기") : l("Loop example", "循环示范", "시범 반복")),
                             icon: audio.isOutput && !originalPlaying ? "stop.fill" : "play.fill", filled: false) {
                    if audio.isOutput && !originalPlaying { audio.stop() }
                    else if lesson.id == fullLesson.id { audio.play(.phrase(example)) }
                    else { audio.play(.phraseLoop(example, period: lesson.lengthInBeats * 60 / Double(bpm))) }
                    originalPlaying = false
                }.accessibilityIdentifier("playExample")
                StudioButton(title: l("Start listening", "开始听我弹", "연주 시작"), icon: "mic.fill") { begin() }
                    .accessibilityIdentifier("startListening")
            }.disabled(audio.mode == .analyzing)
            if let id = lesson.recordingID {
                StudioButton(title: audio.isOutput && originalPlaying ? l("Stop recording", "停止原声", "원음 정지") : l("Hear teacher’s original recording", "听老师的原声示范", "선생님의 원음 듣기"), icon: "waveform", filled: false) {
                    if audio.isOutput && originalPlaying { audio.stop(); originalPlaying = false }
                    else {
                        do { let data = try store.recording(id); originalPlaying = true; audio.playRecording(data) }
                        catch { audio.issue = .file }
                    }
                }.disabled(audio.mode == .analyzing).accessibilityIdentifier("playOriginal")
            }
            if audio.mode == .analyzing {
                ProgressView(l("Analyzing recording…", "正在分析录音…", "녹음 분석 중…"))
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 22) { recordingActions }
                    VStack(alignment: .leading, spacing: 9) { recordingActions }
                }
                .buttonStyle(.plain).foregroundStyle(Ink.forest).font(.footnote.weight(.medium))
            }
        }
        AudioNotice()
    }

    @ViewBuilder private var recordingActions: some View {
        Button { audio.stop(); importing = true } label: {
            Label(l("Analyze an audio file", "分析已有录音", "오디오 파일 분석"), systemImage: "folder")
                .padding(.vertical, 5)
        }
        if lesson == Lesson.catalog[0] {
            Button {
                guard let url = Bundle.main.url(forResource: "SampleTake", withExtension: "wav") else { audio.issue = .file; return }
                audio.analyze(url) { finish($0, sample: true) }
            } label: {
                Label(l("Try a sample take", "试试示例录音", "샘플 연주 체험"), systemImage: "waveform")
                    .padding(.vertical, 5)
            }.accessibilityIdentifier("sampleTake")
        }
    }

    private var example: [Pluck] {
        lesson.notes.map { Pluck(pitch: Double($0.midi), time: $0.beat * 60 / Double(bpm), level: $0.level) }
    }

    private var nextIndex: Int? {
        let next = (latest?.id ?? -1) + 1
        return lesson.notes.indices.contains(next) ? next : nil
    }

    private func prepare(_ focus: Lesson, tempo: Int) {
        audio.stop()
        events = []
        latest = nil
        firstWall = nil
        selectedNote = 0
        revealed = false; usedHint = false; originalPlaying = false
        bpm = tempo
        lesson = focus
        sampleReview = false
        report = nil
    }

    private func begin() {
        events = []; latest = nil; firstWall = nil
        audio.listen { frame in
            guard let note = frame.attack else { return }
            if events.isEmpty { firstWall = Date() }
            events.append(note)
            let beat = 60 / Double(bpm)
            let offset = note.time - events[0].time
            if let i = lesson.notes.indices.min(by: { abs(lesson.notes[$0].beat - offset / beat) < abs(lesson.notes[$1].beat - offset / beat) }) {
                let target = lesson.notes[i]
                latest = NoteReview(id: i, target: target, played: note, timingError: i == 0 ? nil : offset - target.beat * beat, timingWindow: max(0.085, beat * 0.18))
            }
        }
    }

    private func finish(_ notes: [Pluck], sample: Bool = false) {
        audio.stop()
        firstWall = nil
        guard !notes.isEmpty else { audio.issue = .empty; return }
        let take = PracticeTake(lesson: lesson, bpm: sample ? lesson.bpm : bpm, events: notes, teacher: teacher,
                                courseID: course?.id, parentLessonID: lesson.id == fullLesson.id ? nil : fullLesson.id, assignmentNote: course?.assignmentNote,
                                practiceStyle: course?.practiceStyle, usedNoteHint: echo ? usedHint : nil, goalAtPractice: course?.goal)
        sampleReview = sample
        if !sample { store.save(take) }
        report = take
        if spoken { audio.speak(teacher.advice(take.assessment, l), language: l) }
    }
}

struct NoteStrip: View {
    @Environment(\.studioLanguage) private var l
    let notes: [ScoreNote]
    var highlight: Int?
    var select: ((Int) -> Void)? = nil

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    ForEach(notes.indices, id: \.self) { index in entry(index).id(index) }
                }
            }.scrollIndicators(.hidden)
            .onChange(of: highlight) { _, value in if let value { withAnimation { scroll.scrollTo(value, anchor: .center) } } }
        }
    }
    @ViewBuilder private func entry(_ index: Int) -> some View {
        if let action = select {
            Button { action(index) } label: { tile(index) }.buttonStyle(.plain).accessibilityIdentifier("scoreNote-" + String(index))
        } else {
            tile(index)
        }
    }

    private func tile(_ index: Int) -> some View {
        let note = notes[index]
        let active = highlight == index
        let name = Guitar.name(note.midi)
        let beat = (note.beat + 1).formatted(.number.precision(.fractionLength(0...2)).locale(l.locale))
        return VStack(spacing: 4) {
            Text(name).font(.meter(17))
            Text(beat).font(.meter(10)).opacity(0.75)
        }
        .frame(minWidth: 43, minHeight: 53)
        .background(active ? Ink.forest : Ink.card, in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(active ? Ink.forest : Ink.line))
        .foregroundStyle(active ? Ink.card : Ink.main)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name + ", " + l("beat", "拍", "박") + " " + beat)
    }

}

struct ReviewView: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioLibrary.self) private var store
    @Environment(StudioAudio.self) private var audio
    let take: PracticeTake
    let isSample: Bool
    let retry: (Int) -> Void
    let drill: (Lesson) -> Void
    @State private var playingTake = false
    @State private var otherTeacher: String?

    var body: some View {
        let review = take.assessment
        let teacher = take.instructor
        let advice = teacher.advice(review, l)
        VStack(alignment: .leading, spacing: 5) {
            Text(take.lesson.title.text(l)).font(.editorial(32))
            Text("\(take.bpm) BPM  ·  " + (isSample ? l("Sample recording", "示例录音", "샘플 녹음") :
                    take.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(l.locale))))
                .font(.caption).foregroundStyle(Ink.muted)
        }
        HStack(spacing: 10) {
            metric(l("Pitch accuracy", "音高准确率", "음정 정확도"), "\(review.pitchScore)%")
            metric(l("Rhythm accuracy", "节奏准确率", "박자 정확도"), review.rhythmScore.map { "\($0)%" } ?? "—")
        }
        if teacher.focus == .ear, let intervals = review.intervalScore {
            Label(l("Intervals matched · \(intervals)%", "音程正确率 · \(intervals)%", "음정 간격 일치 · \(intervals)%"), systemImage: "ear").font(.headline)
        }
        if let target = take.goalAtPractice, !isSample {
            let met = StudioLibrary.meetsGoal(review, lesson: take.lesson, teacher: teacher, target: target)
            VStack(alignment: .leading, spacing: 4) {
                Label(met ? l("Goal met · \(target)%", "已达标 · 目标 \(target)%", "목표 달성 · \(target)%") : l("Practice toward \(target)%", "继续练习 · 目标 \(target)%", "연습 목표 · \(target)%"), systemImage: met ? "checkmark.circle" : "target").font(.subheadline.weight(.semibold))
                if take.practiceStyle == .echo { Text(take.usedNoteHint == true ? l("Note hint used", "已查看音符提示", "음표 힌트 사용") : l("No note hint used", "未查看音符提示", "음표 힌트 미사용")).font(.caption) }
            }.foregroundStyle(Ink.forest)
        }
        Panel(tint: Ink.sage.opacity(0.68)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(teacher.name.text(l) + " · " + teacher.focus.title(l), systemImage: teacher.focus.symbol).font(.headline)
                    Spacer()
                    Button { audio.speak(advice, language: l) } label: { Image(systemName: "speaker.wave.2").padding(6) }
                        .buttonStyle(.plain).accessibilityLabel(l("Read feedback aloud", "朗读讲评", "피드백 듣기"))
                }
                Text(advice).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if !teacher.cue.text(l).isEmpty { Text(teacher.cue.text(l)).font(.footnote.italic()).foregroundStyle(Ink.muted) }
                if !isSample, let previous = store.previous(for: take), previous.bpm == take.bpm {
                    let n = review.score - previous.assessment.score
                    Text(l("Previous take", "与上次相比", "이전 연습 대비") + "  " + (n > 0 ? "+" : "") + "\(n) " + l("pts", "分", "점"))
                        .font(.caption.weight(.semibold)).foregroundStyle(Ink.muted)
                    if let followUp = teacher.followUp(on: take, after: previous, l) { Text(followUp).font(.footnote) }
                }
            }
        }
        HStack(spacing: 8) {
            StudioButton(title: isSample ? l("Try it yourself", "自己试弹", "직접 연주") : l("Try again", "再练一次", "다시 연습"), icon: "arrow.counterclockwise") { retry(take.bpm) }
            let slow = teacher.slowerTempo(take.bpm)
            if slow < take.bpm {
                StudioButton(title: l("Slow to \(slow)", "慢练 · \(slow)", "\(slow)으로 낮추기"), icon: "metronome", filled: false) { retry(slow) }
            }
        }
        if let row = teacher.priority(in: review), let focus = take.lesson.excerpt(around: row.id) {
            let numbers = "\(focus.range.lowerBound + 1)–\(focus.range.upperBound + 1)"
            StudioButton(title: l("Practice notes \(numbers)", "针对练习 · 第 \(numbers) 音", "\(numbers)번 음 집중 연습"), icon: "repeat", filled: false) { drill(focus.lesson) }
                .accessibilityIdentifier("targetedDrill")
        }
        VStack(alignment: .leading, spacing: 9) {
            SectionTitle(title: l("Note by note", "逐音讲评", "음표별 피드백"))
            ForEach(review.rows) { row in
                HStack(spacing: 10) {
                    Text("\(row.id + 1)").font(.meter(11)).foregroundStyle(Ink.muted).frame(width: 20)
                    Text(Guitar.name(row.target.midi)).font(.meter(15)).frame(width: 39, alignment: .leading)
                    Text(Coach.pitchLabel(row, l)).font(.footnote.weight(.medium))
                        .foregroundStyle(row.pitchOK ? Ink.forest : Ink.clay)
                    Spacer(minLength: 4)
                    if let timing = Coach.timingLabel(row, l) {
                        Text(timing).font(.caption).foregroundStyle(row.timeOK ? Ink.muted : Ink.clay)
                    }
                }.padding(.vertical, 4)
                Divider()
            }
            if review.extras > 0 {
                Text(l("Extra notes: \(review.extras)", "额外拨弦 \(review.extras) 次", "추가 음표 \(review.extras)개")).font(.footnote).foregroundStyle(Ink.clay)
            }
            StudioButton(title: audio.isOutput && playingTake ? l("Stop playback", "停止回放", "재생 정지") : l("Replay detected notes", "回放识别到的音符", "감지된 음표 재생"),
                         icon: "waveform", filled: false) {
                if audio.isOutput && playingTake { audio.stop(); playingTake = false }
                else {
                    let start = take.events.first?.time ?? 0
                    playingTake = true
                    audio.play(.phrase(take.events.map { Pluck(pitch: $0.pitch, time: $0.time - start, level: $0.level) }))
                }
            }
        }
        if !isSample, !store.takes.contains(where: { $0.id == take.id }) {
            StudioButton(title: l("Save this take again", "重新保存本次练习", "이 연습 다시 저장"), icon: "arrow.clockwise", filled: false) { store.save(take) }
        }
        DisclosureGroup(l("Hear a second opinion", "听听另一位老师", "다른 선생님의 의견")) {
            let alternatives = store.teachers.filter { $0.id != teacher.id }
            if let first = alternatives.first {
                let chosen = alternatives.first { $0.id == otherTeacher } ?? first
                VStack(alignment: .leading, spacing: 8) {
                    Picker(l("Teacher", "老师", "선생님"), selection: Binding(get: { chosen.id }, set: { otherTeacher = $0 })) {
                        ForEach(alternatives) { Text($0.name.text(l)).tag($0.id) }
                    }
                    Text(chosen.advice(review, l)).font(.subheadline)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            }
        }.font(.subheadline)
        if !isSample {
            if let note = take.assignmentNote { Label(note, systemImage: "text.bubble").font(.footnote) }
            if let course = store.courses.first(where: { $0.id == take.courseID }) { ReturnAssignment(take: take, course: course) }
            ShareLink(item: take.practiceReport(l), preview: SharePreview(take.lesson.title.text(l))) {
                Label(l("Send review to my teacher", "将练习讲评发给老师", "선생님께 피드백 보내기"), systemImage: "square.and.arrow.up")
            }.buttonStyle(.bordered)
        }
        AudioNotice()
    }

    private func metric(_ label: String, _ value: String) -> some View {
        Panel { VStack(alignment: .leading, spacing: 4) { Text(value).font(.editorial(32)); Text(label).font(.caption).foregroundStyle(Ink.muted) } }
    }
}
