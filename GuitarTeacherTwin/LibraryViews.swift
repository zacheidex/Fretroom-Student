import SwiftUI
import UniformTypeIdentifiers

struct LessonLibraryView: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioLibrary.self) private var store
    @State private var showCourses = false
    @State private var selected: Family?
    let open: (StudioSheet) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Picker(l("Library", "课程库", "라이브러리"), selection: $showCourses) {
                Text(l("Lessons", "课节", "레슨")).tag(false)
                Text(l("Courses", "成套课程", "코스")).tag(true)
            }.pickerStyle(.segmented).accessibilityIdentifier("libraryMode")
            if showCourses { CourseShelf(open: open) } else { lessons }
        }
    }

    @ViewBuilder private var lessons: some View {
            ScrollView(.horizontal) {
                HStack(spacing: 7) {
                    filter(nil, label: l("All", "全部", "전체"))
                    ForEach(Family.allCases, id: \.self) { family in filter(family, label: family.name(l)) }
                }.padding(.vertical, 1)
            }.scrollIndicators(.hidden)
            LazyVStack(spacing: 9) {
                ForEach((store.phrases + Lesson.catalog).filter { selected == nil || $0.family == selected }) { lesson in
                    LessonRow(lesson: lesson) { open(.lesson(lesson)) }
                }
            }
            Panel(tint: Ink.sage.opacity(0.55)) {
                VStack(alignment: .leading, spacing: 12) {
                    Label(l("Teach a phrase", "录制示范乐句", "시범 프레이즈 만들기"), systemImage: "waveform.badge.plus")
                        .font(.headline)
                    Text(l("Record or import a phrase. Choose the notes to keep and whether to include the original audio.",
                           "录制或导入一段示范，选好要保留的音符，也可以随课保存原声。",
                           "프레이즈를 녹음하거나 가져오세요. 보관할 음과 원음 포함 여부를 선택할 수 있어요."))
                        .font(.subheadline).foregroundStyle(Ink.muted)
                    StudioButton(title: l("Capture a phrase", "录制乐句", "프레이즈 녹음"), icon: "plus", filled: false) { open(.capture) }
                        .accessibilityIdentifier("capturePhrase")
                }
            }
    }

    private func filter(_ family: Family?, label: String) -> some View {
        Button { selected = family } label: {
            Text(label).font(.caption.weight(.semibold)).padding(.horizontal, 13).frame(minHeight: 34)
                .foregroundStyle(selected == family ? Ink.card : Ink.muted)
                .background(selected == family ? Ink.forest : Ink.card, in: Capsule())
                .overlay(Capsule().strokeBorder(selected == family ? Ink.forest : Ink.line))
        }.buttonStyle(.plain).accessibilityAddTraits(selected == family ? .isSelected : [])
    }
}

struct ProgressViewContent: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioLibrary.self) private var store
    let open: (StudioSheet) -> Void
    @AppStorage("studio.weeklyDays") private var weeklyGoal = 3
    @State private var exporting = false
    @State private var exportError = false

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let practiced = store.practiceDates
        let counts = days.map { day in practiced.filter { calendar.isDate($0, inSameDayAs: day) }.count }
        VStack(alignment: .leading, spacing: 23) {
            Panel(tint: Ink.sage.opacity(0.68), padding: 20) {
                VStack(alignment: .leading, spacing: 14) {
                    Kicker(text: l("Last seven days", "最近七天", "최근 7일")).foregroundStyle(Ink.muted)
                    let n = counts.reduce(0, +)
                    Text(l("\(n) practice \(n == 1 ? "session" : "sessions")", "\(n) 次练习", "연습 \(n)회")).font(.editorial(29))
                    HStack(spacing: 8) {
                        ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                            VStack(spacing: 7) {
                                ZStack(alignment: .bottom) {
                                    Capsule().fill(Ink.forest.opacity(0.09))
                                    if counts[i] > 0 {
                                        Capsule().fill(Ink.forest)
                                            .frame(height: 38 * CGFloat(counts[i]) / CGFloat(max(1, counts.max() ?? 1)))
                                    }
                                }.frame(width: 11, height: 38)
                                Text(day.formatted(Date.FormatStyle().weekday(.narrow).locale(l.locale)))
                                    .font(.caption2.weight(i == 6 ? .bold : .regular))
                            }.frame(maxWidth: .infinity)
                            .accessibilityLabel(day.formatted(Date.FormatStyle().weekday(.wide).locale(l.locale)) + ", " + String(counts[i]))
                        }
                    }
                    let active = counts.filter { $0 > 0 }.count
                    Divider()
                    Stepper(l("Weekly goal · \(active)/\(weeklyGoal) days", "每周目标 · \(active)/\(weeklyGoal) 天", "주간 목표 · \(active)/\(weeklyGoal)일"),
                            value: $weeklyGoal, in: 1...7).font(.subheadline)
                }
            }
            SectionTitle(title: l("Practice journal", "练习日志", "연습 일지"))
            if store.takes.isEmpty && store.chordJournal.isEmpty {
                Panel {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(l("Your first take goes here.", "第一份练习记录将在这里出现。", "첫 연습을 여기에 기록해요.")).font(.headline)
                        Text(l("Finish a lesson to keep your pitch and timing review.", "完成一节课，即可保存音高和节奏讲评。", "레슨을 마치면 음높이와 타이밍 피드백이 저장돼요."))
                            .font(.subheadline).foregroundStyle(Ink.muted)
                        StudioButton(title: l("Start a lesson", "开始练习", "레슨 시작"), icon: "play.fill") { open(.lesson(store.recommendation)) }
                    }
                }
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(store.takes) { take in HistoryRow(take: take) { open(.review(take)) } }
                }
                ForEach(store.chordJournal) { session in
                    Panel {
                        DisclosureGroup {
                            VStack(alignment: .leading, spacing: 5) {
                                ForEach(Array(session.attempts.enumerated()), id: \.offset) { _, row in
                                    Label(row.target.rawValue + " · " + l("heard ", "听到 ", "감지 ") + row.heard.rawValue,
                                          systemImage: row.target == row.heard ? "checkmark.circle" : "arrow.triangle.2.circlepath")
                                }
                            }.font(.footnote).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 5)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l("Chord changes", "和弦转换", "코드 전환") + " · \(session.correct)/\(session.attempts.count)").font(.headline)
                                Text(session.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(l.locale))).font(.caption).foregroundStyle(Ink.muted)
                            }
                        }
                    }
                }
            }
            StudioButton(title: l("Export practice statistics", "导出练习统计", "연습 통계 내보내기"), icon: "square.and.arrow.up", filled: false) { exporting = true }
            if exportError { Text(l("The file could not be saved.", "无法保存文件。", "파일을 저장할 수 없어요.")).font(.footnote) }
        }.fileExporter(isPresented: $exporting, document: StudioFile(data: Data(store.summaryCSV.utf8)), contentType: .commaSeparatedText, defaultFilename: "Fretroom-practice") { result in
            if case .failure(let error) = result { exportError = (error as NSError).code != NSUserCancelledError } else { exportError = false }
        }
    }
}

struct HistoryRow: View {
    @Environment(\.studioLanguage) private var l
    let take: PracticeTake
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 13) {
                Text("\(take.assessment.score)%").font(.meter(15)).foregroundStyle(Ink.forest)
                    .frame(width: 56, height: 50).background(Ink.sage, in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(take.lesson.title.text(l)).font(.subheadline.weight(.semibold))
                    Text(take.date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(l.locale)))
                        .font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
            }.padding(12).background(Ink.card, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.line))
        }.buttonStyle(.plain)
    }
}

struct SettingsView: View {
    @Environment(\.studioLanguage) private var l
    @Binding var languageID: String
    @AppStorage("studio.spokenReviews") private var spoken = false
    @State private var passSheet = false

    var body: some View {
        SheetCanvas {
            SheetHeader(section: "Fretroom")
            Text(l("Settings", "设置", "설정")).font(.editorial(37))
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: l("App language", "应用语言", "앱 언어"))
                Panel(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(AppLanguage.allCases) { lang in
                            Button { languageID = lang.rawValue } label: {
                                HStack {
                                    Text(lang.nativeName).font(.body)
                                    Spacer()
                                    Image(systemName: languageID == lang.rawValue ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(languageID == lang.rawValue ? Ink.forest : Ink.line)
                                }.padding(.horizontal, 17).frame(minHeight: 49).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityIdentifier("language-\(lang.rawValue)")
                                .accessibilityAddTraits(languageID == lang.rawValue ? .isSelected : [])
                            if lang != .korean { Divider() }
                        }
                    }
                }
            }
            Panel {
                Toggle(isOn: $spoken) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("Spoken reviews", "语音讲评", "음성 피드백")).font(.headline)
                        Text(l("Read your teacher’s feedback aloud after each take.", "每次练习后朗读老师的讲评。", "연습이 끝나면 선생님의 피드백을 읽어 줘요."))
                            .font(.caption).foregroundStyle(Ink.muted)
                    }
                }.toggleStyle(.switch).tint(Ink.forest)
            }
            Label(l("Student audio is analyzed on this device. Shared reviews contain scores and feedback. A teacher can choose to include their original recording in a course.",
                    "学生的琴声在设备上分析，交回的作业包含成绩和讲评。老师可以选择把自己的原声加入课程。", "학생의 연주는 기기에서 분석해요. 제출 파일에는 점수와 피드백이 담겨요. 교사는 원음을 코스에 포함할 수 있어요."),
                  systemImage: "lock").font(.footnote).foregroundStyle(Ink.muted)
            StudioButton(title: "Studio Pass", icon: "square.stack.3d.up", filled: false) { passSheet = true }
            DisclosureGroup(l("Guitar recording credits", "吉他录音来源", "기타 녹음 출처")) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(l("University of Iowa guitar samples, adapted by Nicholaus P. Brosowsky and trimmed for Fretroom.",
                           "原始木吉他采样来自爱荷华大学，由 Nicholaus P. Brosowsky 整理，Fretroom 进行了裁切。",
                           "아이오와 대학교의 기타 샘플을 Nicholaus P. Brosowsky가 편집했고 Fretroom에서 발췌했어요."))
                    Link("tonejs-instruments", destination: URL(string: "https://github.com/nbrosowsky/tonejs-instruments")!)
                    Link("CC BY 3.0", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
            }.font(.footnote).foregroundStyle(Ink.muted)
        }.sheet(isPresented: $passSheet) { PassView() }
    }
}
