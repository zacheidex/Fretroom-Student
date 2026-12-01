import SwiftUI
import UniformTypeIdentifiers
import CoreTransferable

extension UTType {
    nonisolated static let fretroomCourse = UTType(exportedAs: "com.taozhi.fretroom.course", conformingTo: .json)
}

nonisolated struct SharedCourse: Transferable {
    let data: Data
    let name: String
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .fretroomCourse) { (item: Self) in item.data }
            .suggestedFileName { $0.name + ".fretroom" }
    }
}

struct StudioFile: FileDocument {
    static var readableContentTypes: [UTType] { [.fretroomCourse, .fretroomReview, .json, .commaSeparatedText, .html] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = contents
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct TeacherArtwork: View {
    let teacher: TwinTeacher
    var body: some View {
        GeometryReader { p in
            if let portrait = teacher.portrait {
                Image(portrait).resizable().scaledToFill().frame(width: p.size.width, height: p.size.height, alignment: .top).clipped()
            } else {
                ZStack(alignment: .trailing) {
                    LinearGradient(colors: [Ink.forest, Ink.main], startPoint: .leading, endPoint: .trailing)
                    Image(systemName: teacher.focus.symbol).font(.system(size: min(100, p.size.height * 0.55), weight: .thin))
                        .foregroundStyle(Ink.gold.opacity(0.7)).padding(.trailing, p.size.width * 0.1)
                }
            }
        }.accessibilityHidden(true)
    }
}

struct CurrentCourseMenu: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    var body: some View {
        Menu {
            ForEach(store.courses) { course in
                Button { store.activate(course) } label: {
                    if course.id == store.activeCourse.id { Label(course.title.text(l), systemImage: "checkmark") }
                    else { Text(course.title.text(l)) }
                }
            }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "books.vertical")
                Text(store.activeCourse.title.text(l)).lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2)
            }.font(.caption.weight(.semibold)).foregroundStyle(Ink.forest)
        }.menuStyle(.borderlessButton).fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(l("Current course", "当前课程", "현재 코스") + " " + store.activeCourse.title.text(l))
        .accessibilityIdentifier("currentCourseMenu")
    }
}

struct FacultyView: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(StudioPass.self) private var pass
    @Environment(\.studioLanguage) private var l
    let open: (StudioSheet) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack { CurrentCourseMenu(); Spacer(); Button { open(.teacherEditor(nil)) } label: {
                Label(l("Create twin", "创建分身", "트윈 만들기"), systemImage: "plus")
            }.buttonStyle(.plain).font(.caption.weight(.semibold)).accessibilityIdentifier("createTwin") }
            Text(l("Choose who teaches this course.", "选择这套课程的授课老师。", "이 코스를 맡을 선생님을 선택하세요.")).font(.subheadline).foregroundStyle(Ink.muted)
            ForEach(store.teachers) { teacher in
                VStack(alignment: .leading, spacing: 5) {
                    Button { store.assign(teacher, to: store.activeCourse) } label: {
                        ZStack(alignment: .bottomLeading) {
                            TeacherArtwork(teacher: teacher)
                            LinearGradient(colors: [.black.opacity(0.56), .clear], startPoint: .leading, endPoint: .trailing)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(teacher.name.text(l)).font(.editorial(31))
                                Label(teacher.focus.title(l), systemImage: teacher.focus.symbol).font(.caption.weight(.medium))
                            }.foregroundStyle(.white).padding(16)
                            if store.teacher(for: store.activeCourse).id == teacher.id {
                                Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Ink.card, Ink.forest)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12)
                            }
                        }.frame(height: 125).clipShape(RoundedRectangle(cornerRadius: 16)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(teacher.name.text(l) + ", " + teacher.focus.title(l))
                        .accessibilityIdentifier("assign-" + teacher.id)
                        .accessibilityAddTraits(store.teacher(for: store.activeCourse).id == teacher.id ? .isSelected : [])
                    if store.personalTeachers.contains(where: { $0.id == teacher.id }) {
                        Button(l("Edit this twin", "编辑分身", "트윈 편집")) { open(.teacherEditor(teacher)) }
                            .font(.caption).buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct TeacherEditor: View {
    @Environment(\.studioLanguage) private var l
    @Environment(\.dismiss) private var dismiss
    @Environment(StudioLibrary.self) private var store
    @Environment(StudioPass.self) private var pass
    let original: TwinTeacher?
    @State private var name: String
    @State private var cue: String
    @State private var focus: TeachingFocus
    @State private var retry: Int
    @State private var showPass = false

    init(original: TwinTeacher?) {
        self.original = original
        _name = State(initialValue: original?.name.en ?? "")
        _cue = State(initialValue: original?.cue.en ?? "")
        _focus = State(initialValue: original?.focus ?? .pitch)
        _retry = State(initialValue: original?.retryPercent ?? 85)
    }
    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Teacher studio", "教师工作室", "교사 스튜디오"))
            Text(original == nil ? l("Create a twin", "创建老师分身", "교사 트윈 만들기") : l("Edit teacher", "编辑老师", "선생님 편집")).font(.editorial(34))
            VStack(alignment: .leading, spacing: 10) {
                Text(l("Teacher name", "老师名称", "선생님 이름")).font(.headline)
                TextField(l("Name", "姓名", "이름"), text: $name).textFieldStyle(.roundedBorder).accessibilityIdentifier("twinName")
            }
            VStack(alignment: .leading, spacing: 9) {
                Text(l("Listen for", "优先听什么", "우선 평가 항목")).font(.headline)
                ForEach(TeachingFocus.allCases, id: \.self) { f in
                    Button { focus = f } label: {
                        HStack { Label(f.title(l), systemImage: f.symbol); Spacer(); Image(systemName: focus == f ? "checkmark.circle.fill" : "circle") }
                            .padding(11).background(focus == f ? Ink.sage : Ink.card, in: RoundedRectangle(cornerRadius: 10))
                    }.buttonStyle(.plain)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(l("Teaching cue", "教学口令", "지도 문구")).font(.headline)
                TextField(l("What should the student remember?", "希望学生记住什么？", "학생이 기억할 문구를 적으세요."), text: $cue, axis: .vertical)
                    .lineLimit(2...4).textFieldStyle(.roundedBorder)
                Stepper(l("Retry at \(retry)% speed", "以原速的 \(retry)% 复练", "원래 속도의 \(retry)%로 재연습"), value: $retry, in: 55...95, step: 5)
                    .font(.subheadline)
            }
            StudioButton(title: l("Save teacher", "保存老师", "선생님 저장"), icon: "checkmark") {
                let n = name.trimmingCharacters(in: .whitespacesAndNewlines), c = cue.trimmingCharacters(in: .whitespacesAndNewlines)
                let teacher = TwinTeacher(id: original?.id ?? UUID().uuidString, name: Words(n,n,n), focus: focus, cue: Words(c,c,c), retryPercent: retry)
                let result = store.saveTeacher(teacher, hasPass: pass.unlocked)
                if result == .needsPass { showPass = true }
                if result == .saved { dismiss() }
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || cue.count > 400)
        }.sheet(isPresented: $showPass) { PassView() }
    }
}

struct CourseShelf: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    let open: (StudioSheet) -> Void
    @State private var importing = false
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 8) {
                StudioButton(title: l("Build a course", "编排课程", "코스 만들기"), icon: "plus") { open(.courseEditor(nil)) }
                    .accessibilityIdentifier("buildCourse")
                StudioButton(title: l("Import file", "导入作业", "파일 가져오기"), icon: "square.and.arrow.down", filled: false) { importing = true }
            }
            if !message.isEmpty { Text(message).font(.footnote).foregroundStyle(Ink.forest) }
            ForEach(store.courses) { course in
                Button { open(.course(course)) } label: {
                    Panel {
                        HStack {
                            VStack(alignment: .leading, spacing: 7) {
                                Kicker(text: store.teacher(for: course).name.text(l)).foregroundStyle(Ink.clay)
                                Text(course.title.text(l)).font(.editorial(24))
                                let done = course.lessons.filter { store.mastered($0, in: course) }.count
                                Text(l("\(done) / \(course.lessons.count) lessons mastered", "已掌握 \(done) / \(course.lessons.count) 节", "완료한 레슨 \(done) / \(course.lessons.count)")).font(.caption).foregroundStyle(Ink.muted)
                            }
                            Spacer(); Image(systemName: "chevron.right").font(.caption)
                        }
                    }
                }.buttonStyle(.plain).accessibilityIdentifier("course-" + course.id)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.fretroomCourse, .fretroomReview, .json]) { result in
            do {
                let url = try result.get()
                let course = try store.openFile(url)
                message = l("Ready to practice", "已可跟练", "연습 준비 완료") + " · " + course.title.text(l)
                open(.course(course))
            } catch {
                if (error as NSError).code != NSUserCancelledError { message = l("Choose a course pack or a review for a course in your library.", "请选择课程包，或选择课程库中已有课程的学生讲评。", "코스 팩 또는 보유한 코스의 학생 피드백을 선택하세요.") }
            }
        }
    }
}

struct CourseEditor: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(StudioPass.self) private var pass
    @Environment(\.studioLanguage) private var l
    @Environment(\.dismiss) private var dismiss
    let original: TwinCourse?
    @State private var name: String
    @State private var chosen: [Lesson]
    @State private var note: String
    @State private var capturing = false
    @State private var invalid = false
    @State private var chordSequence: [OpenChord]
    @State private var practiceStyle: PracticeStyle
    @State private var goal: Int
    @State private var teacherID: String
    @State private var showPass = false

    init(original: TwinCourse?, adding lesson: Lesson? = nil) {
        self.original = original
        _name = State(initialValue: original?.title.en ?? "")
        var initial = original?.lessons ?? []
        if let lesson, !initial.contains(where: { $0.id == lesson.id }) { initial.append(lesson) }
        _chosen = State(initialValue: initial)
        _practiceStyle = State(initialValue: original?.practiceStyle ?? .guided)
        _goal = State(initialValue: original?.goal ?? 82)
        _note = State(initialValue: original?.assignmentNote ?? "")
        _chordSequence = State(initialValue: original?.chordSequence ?? [])
        _teacherID = State(initialValue: original?.teacher.id ?? TwinTeacher.jun.id)
    }
    private var options: [Lesson] {
        var list = chosen
        for lesson in store.phrases + Lesson.catalog where !list.contains(where: { $0.id == lesson.id }) { list.append(lesson) }
        return list
    }

    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Teacher studio", "教师工作室", "교사 스튜디오"))
            Text(l("Course builder", "编排课程", "코스 편집")).font(.editorial(34))
            TextField(l("Course title", "课程名称", "코스 제목"), text: $name).textFieldStyle(.roundedBorder).accessibilityIdentifier("courseName")
            Picker(l("Teacher", "授课老师", "담당 선생님"), selection: $teacherID) {
                ForEach(store.teachers) { teacher in Text(teacher.name.text(l)).tag(teacher.id) }
            }.accessibilityIdentifier("courseTeacherPicker")
            TextField(l("Assignment note (optional)", "给学生的作业要求（选填）", "과제 안내 (선택 사항)"), text: $note, axis: .vertical)
                .lineLimit(1...4).textFieldStyle(.roundedBorder)
            VStack(alignment: .leading, spacing: 8) {
                Text(l("Practice format", "跟练方式", "연습 방식")).font(.headline)
                Picker(l("Practice format", "跟练方式", "연습 방식"), selection: $practiceStyle) {
                    ForEach(PracticeStyle.allCases, id: \.self) { Text($0.title(l)).tag($0) }
                }.pickerStyle(.segmented)
                Stepper(l("Mastery target · \(goal)%", "掌握目标 · \(goal)%", "숙달 목표 · \(goal)%"), value: $goal, in: 65...100)
            }
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: l("Lesson sequence", "课节顺序", "레슨 순서"))
                Text(l("Select lessons in teaching order. Tap a selected lesson to remove it.", "按授课顺序选择课节，再点一次可移出。", "가르칠 순서대로 선택하세요. 다시 누르면 제외돼요.")).font(.footnote).foregroundStyle(Ink.muted)
                Button { capturing = true } label: { Label(l("Record a demonstration", "录制一段新示范", "새 시범 녹음"), systemImage: "waveform.badge.plus") }
                    .buttonStyle(.bordered).disabled(chosen.count >= 32)
                ForEach(options) { lesson in
                    let index = chosen.firstIndex { $0.id == lesson.id }
                    Button {
                        if let index { chosen.remove(at: index) }
                        else if chosen.count < 32 { chosen.append(lesson) }
                    } label: {
                        HStack {
                            Text(index.map { String($0 + 1) } ?? "+").font(.meter(14)).frame(width: 28)
                            Text(lesson.title.text(l)).font(.subheadline); Spacer()
                            if index != nil { Image(systemName: "checkmark").font(.caption) }
                        }.padding(10).background(index == nil ? Ink.card : Ink.sage, in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain).accessibilityIdentifier("coursePick-" + lesson.id)
                }
            }
            DisclosureGroup(l("Chord assignment", "和弦作业", "코드 과제")) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(l("Tap chords in playing order. Choose 2–16.", "按演奏顺序点选 2 至 16 个和弦。", "연주할 순서대로 코드를 2~16개 선택하세요.")).font(.footnote)
                    ScrollView(.horizontal) {
                        HStack { ForEach(OpenChord.allCases) { c in Button(c.rawValue) { if chordSequence.count < 16 { chordSequence.append(c) } }.buttonStyle(.bordered) } }
                    }
                    if !chordSequence.isEmpty {
                        Text(chordSequence.map(\.rawValue).joined(separator: " → ")).font(.subheadline)
                        Button(l("Undo last chord", "撤销最后一个", "마지막 코드 취소")) { chordSequence.removeLast() }.font(.caption)
                    }
                }.padding(.top, 7)
            }
            if invalid { Text(l("Check the lesson names and recordings, then save again.", "请检查课节名称与示范，再次保存。", "레슨 이름과 시범을 확인하고 다시 저장하세요.")).font(.footnote) }
        }.safeAreaInset(edge: .bottom, spacing: 0) {
            StudioButton(title: l("Save course", "保存课程", "코스 저장"), icon: "checkmark") {
                guard let teacher = store.teachers.first(where: { $0.id == teacherID }) else { return }
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                let directions = note.trimmingCharacters(in: .whitespacesAndNewlines)
                let c = TwinCourse(id: original?.id ?? UUID().uuidString, title: Words(title,title,title), teacher: teacher, lessons: chosen, chordSequence: chordSequence.isEmpty ? nil : chordSequence, assignmentNote: directions.isEmpty ? nil : directions,
                                   practiceStyle: practiceStyle == .guided ? nil : practiceStyle, masteryTarget: goal == 82 ? nil : goal)
                let result = store.saveCourse(c, hasPass: pass.unlocked)
                if result == .saved { dismiss() } else if result == .needsPass { showPass = true }
                else { invalid = true }
            }.disabled(chordSequence.count == 1 || chosen.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 100 || note.count > 500)
            .frame(maxWidth: 630).padding(.horizontal, 23).padding(.vertical, 8).frame(maxWidth: .infinity).background(Ink.paper)
        }.sheet(isPresented: $showPass) { PassView() }
        .sheet(isPresented: $capturing) { CaptureView { chosen.append($0) } }
    }
}

struct CourseDetail: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    let original: TwinCourse
    @State private var selected: Lesson?
    @State private var editing = false
    @State private var practicingChords = false
    @State private var exporting = false
    @State private var document: StudioFile?
    @State private var packData: Data?
    @State private var fileError = false
    @State private var fileType = UTType.fretroomCourse
    private var course: TwinCourse { store.courses.first { $0.id == original.id } ?? original }
    private var teacher: TwinTeacher { store.teacher(for: course) }
    private var editableCourse: TwinCourse {
        var copy = course
        copy.teacher = teacher
        return copy
    }
    private var filename: String { "Fretroom-" + String(course.title.text(l).prefix(70)).replacingOccurrences(of: "/", with: "-") }

    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Course", "课程", "코스"))
            Text(course.title.text(l)).font(.editorial(34))
            Text((course.practiceStyle ?? .guided).title(l) + " · " + l("Mastery target \(course.goal)%", "掌握目标 \(course.goal)%", "숙달 목표 \(course.goal)%")).font(.subheadline).foregroundStyle(Ink.muted)
            if let note = course.assignmentNote { Label(note, systemImage: "text.bubble").font(.subheadline).foregroundStyle(Ink.forest) }
            if !store.returns(for: course).isEmpty { StudentReturns(course: course) }
            Picker(l("Course teacher", "课程老师", "담당 선생님"), selection: Binding(get: { teacher.id }, set: { id in
                if let profile = store.teachers.first(where: { $0.id == id }) { store.assign(profile, to: course) }
            })) { ForEach(store.teachers) { t in Text(t.name.text(l)).tag(t.id) } }
            StudioButton(title: l("Continue this course", "跟练这套课程", "이 코스 이어 하기"), icon: "play.fill") {
                if store.activate(course) { selected = store.next(in: course) }
            }
            ForEach(course.lessons) { lesson in LessonRow(lesson: lesson) { if store.activate(course) { selected = lesson } } }
            if let chords = course.chordSequence {
                StudioButton(title: chords.map(\.rawValue).joined(separator: " → "), icon: "guitars", filled: false) { practicingChords = true }
            }
            if let data = packData {
                ShareLink(item: SharedCourse(data: data, name: filename), preview: SharePreview(course.title.text(l))) {
                    Label(l("Share assignment", "分享课程作业", "과제 공유"), systemImage: "square.and.arrow.up")
                }.buttonStyle(.borderedProminent).accessibilityIdentifier("shareCourse")
            }
            StudioButton(title: l("Save course pack to Files", "将课程包存到文件", "코스 팩을 파일에 저장"), icon: "folder", filled: false) {
                if let data = packData {
                    document = StudioFile(data: data)
                    fileType = .fretroomCourse
                    exporting = true
                }
            }.disabled(packData == nil)
            StudioButton(title: l("Save browser classroom", "保存网页版课堂", "브라우저 교실 저장"), icon: "globe", filled: false) {
                do {
                    guard let packData else { return }
                    document = try StudioFile(data: BrowserLesson.page(pack: packData))
                    fileType = .html
                    exporting = true
                } catch { fileError = true }
            }.disabled(packData == nil)
            Text(l("A self-contained HTML lesson for phones and computers. Students can practice single-note assignments and send you their review.", "导出后，在手机或电脑浏览器中打开 HTML 文件即可练单音作业，并把讲评发回给你。", "HTML 파일을 휴대전화나 컴퓨터 브라우저에서 열어 단음 과제를 연습하고 피드백을 보낼 수 있어요.")).font(.footnote).foregroundStyle(Ink.muted)
            if course.receivedFrom == nil && store.personalCourses.contains(where: { $0.id == course.id }) {
                Button(l("Edit course", "编辑课程", "코스 편집")) { editing = true }.buttonStyle(.plain)
            }
            if fileError { Text(l("The pack could not be saved.", "无法保存课程包。", "팩을 저장할 수 없어요.")).font(.footnote).foregroundStyle(Ink.clay) }
        }
        .task(id: editableCourse) {
            packData = nil
            do { packData = try store.export(course, teacher: teacher); fileError = false }
            catch { fileError = true }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: fileType, defaultFilename: filename) { result in
            switch result {
            case .success: store.recordExport(); fileError = false
            case .failure(let error): fileError = (error as NSError).code != NSUserCancelledError
            }
        }
        .sheet(item: $selected) { lesson in LessonStudio(lesson: lesson, course: course, teacher: teacher) }
        .sheet(isPresented: $editing) { CourseEditor(original: editableCourse) }
        .sheet(isPresented: $practicingChords) { ChordRoom(assignment: course.chordSequence, courseID: course.id) }
    }
}

struct ReturnAssignment: View {
    @Environment(\.studioLanguage) private var l
    @AppStorage("studio.studentAlias") private var alias = ""
    @State private var exporting = false
    @State private var failed = false
    let take: PracticeTake
    let course: TwinCourse

    var body: some View {
        DisclosureGroup(l("Return this assignment", "交回这份作业", "과제 제출")) {
            VStack(alignment: .leading, spacing: 9) {
                Text(l("Choose the name your teacher will see on your review.", "填写老师用来辨认你的名字或昵称。", "선생님이 피드백에서 볼 이름이나 별명을 입력하세요.")).font(.footnote).foregroundStyle(Ink.muted)
                TextField(l("Student name or nickname", "学生姓名或昵称", "학생 이름 또는 별명"), text: $alias).textFieldStyle(.roundedBorder)
                if let receipt = PracticeReturn(take: take, course: course, learner: alias),
                   let data = try? JSONEncoder().encode(receipt) {
                    ShareLink(item: SharedReturn(data: data), preview: SharePreview(receipt.title.text(l))) {
                        Label(l("Share assignment result", "分享作业结果", "과제 결과 공유"), systemImage: "square.and.arrow.up")
                    }.buttonStyle(.borderedProminent)
                    Button(l("Save result to Files", "将作业结果存到文件", "결과를 파일에 저장")) { exporting = true }.buttonStyle(.bordered)
                        .fileExporter(isPresented: $exporting, document: StudioFile(data: data), contentType: .fretroomReview, defaultFilename: "Fretroom-review") { result in
                            if case .failure(let error) = result { failed = (error as NSError).code != NSUserCancelledError }
                        }
                }
                if failed { Text(l("The result could not be saved.", "保存作业结果失败。", "결과를 저장할 수 없어요.")).font(.footnote) }
            }.padding(.top, 8)
        }
    }
}

struct StudentReturns: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioLibrary.self) private var store
    let course: TwinCourse

    var body: some View {
        let all = store.returns(for: course)
        let learners = Set(all.map(\.learner)).sorted()
        Panel(tint: Ink.sage) {
            VStack(alignment: .leading, spacing: 9) {
                SectionTitle(title: l("Student reviews", "学生交回的作业", "학생 제출 기록"))
                ForEach(learners, id: \.self) { name in
                    let submitted = all.filter { $0.learner == name }
                    DisclosureGroup(name + " · " + l("\(submitted.count) submitted", "\(submitted.count) 次提交", "\(submitted.count)회 제출")) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(submitted) { r in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(r.title.text(l) + " · \(r.bpm) BPM").font(.subheadline.weight(.semibold))
                                    let date = Date(timeIntervalSince1970: r.date).formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(l.locale))
                                    Text(date + " · " + l("Pitch \(r.pitch)%", "音高 \(r.pitch)%", "음정 \(r.pitch)%") + (r.rhythm.map { l(" · Rhythm \($0)%", " · 节奏 \($0)%", " · 리듬 \($0)%") } ?? ""))
                                        .font(.caption)
                                    Text(r.advice.text(l)).font(.footnote)
                                    if let score = r.intervalAccuracy { Text(l("Intervals · \(score)%", "音程 · \(score)%", "음정 간격 · \(score)%")).font(.caption) }
                                    if let target = r.targetPercent, let met = r.goalMet {
                                        Text(met ? l("Reached the \(target)% goal", "已达到 \(target)% 的目标", "\(target)% 목표 달성") : l("Working toward \(target)%", "正向 \(target)% 的目标练习", "\(target)%를 목표로 연습 중")).font(.caption)
                                    }
                                    if let hint = r.usedNoteHint { Text(hint ? l("Note hint used", "使用过音符提示", "음표 힌트 사용") : l("No note hint used", "未查看音符提示", "음표 힌트 미사용")).font(.caption) }
                                    if let previous = submitted.first(where: { $0.date < r.date && $0.bpm == r.bpm && $0.lessonID == r.lessonID && $0.scoreSignature == r.scoreSignature }) {
                                        let delta = r.pitch - previous.pitch
                                        Text(l("Pitch change", "音高准确率变化", "음정 정확도 변화") + " · " + (delta > 0 ? "+" : "") + "\(delta) " + l("pts", "个百分点", "퍼센트포인트")).font(.caption.weight(.semibold))
                                    }
                                }
                                Divider()
                            }
                        }.padding(.top, 6)
                    }.font(.subheadline)
                }
            }
        }
    }
}
