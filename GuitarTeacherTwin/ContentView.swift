import SwiftUI

enum StudioTab: CaseIterable {
    case studio, lessons, teachers, progress

    func label(_ l: AppLanguage) -> String {
        switch self {
        case .studio: l("Studio", "练习室", "스튜디오")
        case .lessons: l("Lessons", "课程", "레슨")
        case .teachers: l("Teachers", "老师", "선생님")
        case .progress: l("Progress", "进度", "연습 기록")
        }
    }
    func label(_ l: AppLanguage, in workspace: StudioWorkspace) -> String {
        guard workspace == .teacher else { return label(l) }
        switch self {
        case .studio: return l("Desk", "工作台", "작업실")
        case .lessons: return l("Courses", "课程", "코스")
        case .teachers: return label(l)
        case .progress: return l("Submissions", "学生作业", "제출함")
        }
    }

    var icon: String {
        switch self {
        case .studio: "square.grid.2x2"
        case .lessons: "music.note.list"
        case .teachers: "person.2"
        case .progress: "chart.xyaxis.line"
        }
    }
}

enum StudioSheet: Identifiable {
    case settings, lesson(Lesson), tuner, tempo, capture, teacherCapture, placeDemo(Lesson), review(PracticeTake), chords, teacherEditor(TwinTeacher?), courseEditor(TwinCourse?), course(TwinCourse)

    var id: String {
        switch self {
        case .chords: "chords"
        case .teacherEditor(let teacher): "editTeacher-" + (teacher?.id ?? "new")
        case .courseEditor(let course): "editCourse-" + (course?.id ?? "new")
        case .course(let c): "course-" + c.id
        case .settings: "settings"
        case .lesson(let l): "lesson-" + l.id
        case .tuner: "tuner"
        case .tempo: "tempo"
        case .capture: "capture"
        case .teacherCapture: "teacherCapture"
        case .placeDemo(let lesson): "place-" + lesson.id
        case .review(let r): r.id.uuidString
        }
    }
}

struct ContentView: View {
    @Environment(StudioLibrary.self) private var library
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("studio.language") private var languageID = AppLanguage.english.rawValue
    @AppStorage("studio.workspace") private var workspace = StudioWorkspace.student
    @State private var audio = StudioAudio()
    @State private var tab = StudioTab.studio
    @State private var sheet: StudioSheet?
    @State private var pendingCourse: TwinCourse?
    @State private var savedDemo: Lesson?
    @State private var invalidPack = false
    private var l: AppLanguage { AppLanguage(rawValue: languageID) ?? .english }

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 790
            HStack(spacing: 0) {
                if wide {
                    sidebar.frame(width: geometry.size.width >= 1050 ? 202 : 164)
                    Rectangle().fill(Ink.line).frame(width: 1)
                }
                VStack(spacing: 0) {
                    if !wide {
                        HStack { Brand(); Spacer(); settingsButton }
                            .padding(.horizontal, 21).padding(.vertical, 9)
                        Rectangle().fill(Ink.line).frame(height: 0.8)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: wide ? 25 : 18) {
                            heading
                            if tab == .studio {
                                Picker(l("Workspace", "工作台", "작업 공간"), selection: $workspace) {
                                    ForEach(StudioWorkspace.allCases, id: \.self) { mode in Text(mode.title(l)).tag(mode) }
                                }.pickerStyle(.segmented).frame(maxWidth: 370).accessibilityIdentifier("workspace")
                            }
                            switch tab {
                            case .studio:
                                if workspace == .teacher { TeacherDesk(open: { sheet = $0 }) }
                                else { Dashboard(wide: wide && geometry.size.width >= 1070, open: { sheet = $0 }, lessons: { tab = .lessons }) }
                            case .teachers: FacultyView(open: { sheet = $0 })
                            case .lessons:
                                if workspace == .teacher { CourseShelf(open: { sheet = $0 }) }
                                else { LessonLibraryView(open: { sheet = $0 }) }
                            case .progress:
                                if workspace == .teacher { AssignmentFiles(teacher: true, open: { sheet = $0 }) }
                                else { ProgressViewContent(open: { sheet = $0 }) }
                            }
                        }.frame(maxWidth: 1080).padding(.horizontal, wide ? 34 : 20)
                            .padding(.top, wide ? 37 : 19).padding(.bottom, 28)
                            .frame(maxWidth: .infinity)
                    }.id(tab)
                    if !wide { bottomBar }
                }
            }
        }
        .background(Ink.paper.ignoresSafeArea()).foregroundStyle(Ink.main)
        .sheet(item: $sheet, onDismiss: {
            audio.stop()
            if let pendingCourse { self.pendingCourse = nil; sheet = .course(pendingCourse) }
            else if let savedDemo { self.savedDemo = nil; sheet = .placeDemo(savedDemo) }
        }) { destination in
            Group {
                switch destination {
                case .settings: SettingsView(languageID: $languageID)
                case .lesson(let lesson):
                    let course = library.context(for: lesson)
                    LessonStudio(lesson: lesson, course: course, teacher: library.teacher(for: course))
                case .review(let take):
                    let course = library.courses.first { $0.id == take.courseID }
                    let full = course?.lessons.first { $0.id == take.parentLessonID } ?? take.lesson
                    LessonStudio(lesson: full, previous: take, course: course, teacher: take.instructor)
                case .teacherEditor(let original): TeacherEditor(original: original)
                case .courseEditor(let original): CourseEditor(original: original)
                case .course(let course): CourseDetail(original: course)
                case .chords: ChordRoom()
                case .tuner: TunerView()
                case .tempo: MetronomeView()
                case .capture: CaptureView()
                case .teacherCapture: CaptureView { savedDemo = $0 }
                case .placeDemo(let lesson): PlaceDemonstration(lesson: lesson)
                }
            }
            .environment(\.studioLanguage, l).environment(\.locale, l.locale)
            .environment(audio).environment(library)
            .presentationDragIndicator(.visible)
            .preferredColorScheme(.light)
        }
        .environment(\.studioLanguage, l).environment(\.locale, l.locale)
        .environment(audio).tint(Ink.forest)
        .preferredColorScheme(.light)
        .onChange(of: scenePhase) { _, phase in if phase == .background { audio.stop() } }
        .onOpenURL { url in
            do {
                let course = try library.openFile(url)
                if sheet == nil { sheet = .course(course) } else { pendingCourse = course }
            } catch { invalidPack = true }
        }
        .alert(l("This file could not be opened", "无法打开这份文件", "파일을 열 수 없어요"), isPresented: $invalidPack) {
            Button(l("OK", "好", "확인")) {}
        } message: { Text(l("Choose a Fretroom course pack, or open its matching course before importing a student review.", "请选择 Fretroom 课程包。接收学生讲评前，请先导入对应课程。", "Fretroom 코스 팩을 선택하세요. 학생 피드백을 받으려면 먼저 해당 코스를 가져오세요.")) }
        .alert(l("Practice storage", "练习存储", "연습 기록 저장"), isPresented: Binding(get: { library.storageError }, set: { library.storageError = $0 })) {
            Button(l("OK", "好", "확인")) { library.storageError = false }
        } message: { Text(l("Your practice library could not be read or saved. Check available space and try again.", "无法读取或保存练习记录。请检查可用空间后重试。", "연습 기록을 읽거나 저장할 수 없어요. 저장 공간을 확인한 뒤 다시 시도하세요.")) }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 5) {
            if tab == .studio {
                let date = Date.now.formatted(Date.FormatStyle().weekday(.wide).month(.wide).day().locale(l.locale))
                Kicker(text: date).foregroundStyle(Ink.muted)
            }
            Text(workspace == .teacher && tab != .teachers ? (tab == .studio ? l("Teacher desk", "教师工作台", "교사 작업실") : tab.label(l, in: workspace)) : tab == .studio ? l("Practice room", "练习室", "연습실") :
                    tab == .teachers ? l("Teaching studio", "老师工作室", "교사 스튜디오") : tab == .lessons ? l("Lesson library", "课程库", "레슨 라이브러리") : l("Your progress", "我的进度", "나의 연습 기록"))
                .font(.editorial(40)).tracking(-1.6)
        }.accessibilityAddTraits(.isHeader)
    }

    private var settingsButton: some View {
        RoundButton(symbol: "slider.horizontal.3", label: l("Settings", "设置", "설정")) { sheet = .settings }
            .accessibilityIdentifier("settings")
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 28) {
            Brand().padding(.top, 35).padding(.horizontal, 16)
            VStack(spacing: 5) {
                ForEach(StudioTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        HStack(spacing: 12) {
                            Image(systemName: item.icon).frame(width: 20)
                            Text(item.label(l, in: workspace)).font(.subheadline.weight(.medium))
                            Spacer()
                        }.padding(.horizontal, 14).frame(height: 43)
                            .background(item == tab ? Ink.sage : .clear, in: RoundedRectangle(cornerRadius: 11))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("tab-\(item)")
                }
            }.padding(.horizontal, 10)
            Spacer()
            Button { sheet = .settings } label: {
                Label(l("Settings", "设置", "설정"), systemImage: "slider.horizontal.3").font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(18)
            }.buttonStyle(.plain).accessibilityIdentifier("settings")
        }.background(Ink.card.opacity(0.6))
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Ink.line).frame(height: 0.8)
            HStack(spacing: 0) {
                ForEach(StudioTab.allCases, id: \.self) { item in
                    Button { tab = item } label: {
                        VStack(spacing: 4) {
                            Image(systemName: item.icon).font(.system(size: 19, weight: item == tab ? .semibold : .regular))
                            Text(item.label(l, in: workspace)).font(.caption2.weight(item == tab ? .bold : .medium))
                        }.frame(maxWidth: .infinity).frame(height: 54)
                        .foregroundStyle(item == tab ? Ink.forest : Ink.muted)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("tab-\(item)")
                        .accessibilityAddTraits(item == tab ? .isSelected : [])
                }
            }
        }.background(Ink.card.ignoresSafeArea(edges: .bottom))
    }
}

struct Dashboard: View {
    #if os(iOS)
    @State private var showingStudentRoom = false
    #endif
    @Environment(\.studioLanguage) private var l
    @Environment(StudioLibrary.self) private var store
    let wide: Bool
    let open: (StudioSheet) -> Void
    let lessons: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            #if os(iOS)
            StudioButton(title: l("Spanish Romance practice room", "西班牙罗曼史练习室", "스페인 로망스 연습실"), icon: "waveform") { showingStudentRoom = true }
                .accessibilityIdentifier("studentPracticeRoom")
                .sheet(isPresented: $showingStudentRoom) { StudentPracticeRoom() }
            #endif
            if wide {
                HStack(alignment: .top, spacing: 22) {
                    hero.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 24) { plan; tools }.frame(maxWidth: .infinity)
                }
            } else { hero; plan; tools }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: l("My assignments", "我的作业", "나의 과제"))
                AssignmentFiles(teacher: false, open: open)
            }
            if wide {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: l("More to play", "更多跟练", "다른 연습곡"))
                    HStack(spacing: 12) {
                        ForEach(Lesson.catalog.filter { $0.id != store.recommendation.id }.prefix(2)) { lesson in
                            LessonRow(lesson: lesson) { open(.lesson(lesson)) }
                        }
                    }
                }
            }
            if let last = store.takes.first {
                VStack(alignment: .leading, spacing: 10) {
                    SectionTitle(title: l("Last practice", "上次练习", "최근 연습"))
                    HistoryRow(take: last) { open(.review(last)) }
                }
            }
        }
    }

    private var instructor: TwinTeacher { store.teacher(for: store.context(for: store.recommendation)) }

    private var hero: some View {
        ZStack(alignment: .leading) {
            TeacherArtwork(teacher: instructor)
            LinearGradient(colors: [.black.opacity(0.50), .black.opacity(0.17), .clear], startPoint: .leading, endPoint: .trailing)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Image(systemName: "waveform").font(.system(size: 12, weight: .semibold)).foregroundStyle(Ink.gold)
                    Kicker(text: l("Digital twin", "数字分身", "디지털 트윈"))
                }.fixedSize().padding(.horizontal, 10).padding(.vertical, 6)
                    .background(.black.opacity(0.35), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.7))
                Spacer()
                Text(instructor.name.text(l)).lineLimit(2).font(.editorial(wide ? 51 : 44)).tracking(-1.8)
                Text(instructor.focus.title(l))
                    .font(.subheadline).foregroundStyle(.white.opacity(0.89)).padding(.top, 2)
                Button { open(.lesson(store.recommendation)) } label: {
                    HStack(spacing: 13) {
                        Text(l("Start lesson", "开始上课", "레슨 시작")).font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold))
                    }.padding(.horizontal, 16).frame(minHeight: 41).background(Ink.card, in: Capsule()).foregroundStyle(Ink.main)
                }.buttonStyle(.plain).padding(.top, 16).accessibilityIdentifier("startLesson")
            }.padding(wide ? 25 : 21)
        }
        .frame(height: wide ? 303 : 235)
        .foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 21))
    }

    private var plan: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: l("On the stand", "今日练习", "오늘의 연습"), link: l("All lessons", "全部课程", "모든 레슨"), action: lessons)
            CurrentCourseMenu()
            LessonRow(lesson: store.recommendation) { open(.lesson(store.recommendation)) }
        }
    }

    private var tools: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: l("Practice tools", "练琴工具", "연습 도구"))
            HStack(spacing: 12) {
                tool(.tuner, l("Tuner", "调音器", "튜너"), l("Standard tuning", "标准调弦", "표준 튜닝"), .tuner)
                tool(.tempo, l("Metronome", "节拍器", "메트로놈"), l("Keep the pulse", "稳定节拍", "박자 맞추기"), .tempo)
            }
            Button { open(.chords) } label: {
                HStack {
                    Label(l("Chord changes", "和弦转换", "코드 전환"), systemImage: "guitars")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(l("8 open chords", "8 个开放和弦", "오픈 코드 8개")).font(.caption).foregroundStyle(Ink.muted)
                    Image(systemName: "chevron.right").font(.caption)
                }.padding(13).background(Ink.card, in: RoundedRectangle(cornerRadius: 13))
                    .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Ink.line))
            }.buttonStyle(.plain).accessibilityIdentifier("chords")

        }
    }

    private func tool(_ kind: InstrumentDrawing.Kind, _ title: String, _ subtitle: String, _ sheet: StudioSheet) -> some View {
        Button { open(sheet) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top) {
                    InstrumentDrawing(kind: kind).frame(width: 66, height: 43)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .medium)).foregroundStyle(Ink.muted).padding(.top, 3)
                }
                Text(title).font(.headline).padding(.top, 5)
                Text(subtitle).font(.caption).foregroundStyle(Ink.muted)
            }.padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
                .background(kind == .tuner ? Ink.sage.opacity(0.84) : Ink.sand.opacity(0.72), in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain).accessibilityIdentifier(kind == .tuner ? "tuner" : "metronome")
    }
}

struct LessonRow: View {
    @Environment(\.studioLanguage) private var l
    let lesson: Lesson
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                FretTile(family: lesson.family).frame(width: 60, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Kicker(text: lesson.family.name(l)).foregroundStyle(Ink.muted)
                    Text(lesson.title.text(l)).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text("\(l.noteCount(lesson.notes.count))  ·  \(lesson.bpm) BPM").font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.right").font(.caption.weight(.medium)).foregroundStyle(Ink.muted)
            }.padding(12).background(Ink.card, in: RoundedRectangle(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Ink.line))
        }.buttonStyle(.plain).accessibilityIdentifier("lesson-\(lesson.id)")
    }
}

#Preview { ContentView().environment(StudioLibrary()).environment(StudioPass()) }
