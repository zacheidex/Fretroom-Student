import SwiftUI
import UniformTypeIdentifiers

enum StudioWorkspace: String, CaseIterable {
    case student, teacher
    func title(_ l: AppLanguage) -> String {
        self == .student ? l("Student", "学生", "학생") : l("Teacher", "教师", "교사")
    }
}

struct TeacherDesk: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    let open: (StudioSheet) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Panel(tint: Ink.sage, padding: 21) {
                VStack(alignment: .leading, spacing: 12) {
                    Image(systemName: "waveform").font(.title2).foregroundStyle(Ink.forest)
                    Text(l("Record a demonstration", "录制示范", "시범 녹음")).font(.editorial(29))
                    Text(l("Play or import a phrase, listen back, then add it to a course.", "弹一段或导入录音，试听后加入自己的课程。", "프레이즈를 연주하거나 가져와서 들어 보고 코스에 담으세요.")).font(.subheadline).foregroundStyle(Ink.muted)
                    StudioButton(title: l("Record or import", "录制或导入", "녹음 또는 가져오기"), icon: "mic.fill") { open(.teacherCapture) }
                        .accessibilityIdentifier("deskCapture")
                }
            }
            let authored = store.personalCourses.filter { $0.receivedFrom == nil }
            SectionTitle(title: l("My courses", "我编的课程", "내가 만든 코스"), link: authored.isEmpty ? nil : l("Create course", "编排新课", "코스 만들기")) { open(.courseEditor(nil)) }
            if authored.isEmpty {
                StudioButton(title: l("Build your first course", "编排第一套课程", "첫 코스 만들기"), icon: "books.vertical", filled: false) { open(.courseEditor(nil)) }
            } else {
                ForEach(authored) { course in WorkspaceCourseRow(course: course) { open(.course(course)) } }
            }
            if !store.phrases.isEmpty {
                SectionTitle(title: l("Saved demonstrations", "已存示范", "저장된 시범"))
                ForEach(store.phrases) { phrase in
                    Button { open(.placeDemo(phrase)) } label: {
                        Label(phrase.title.text(l), systemImage: phrase.recordingID == nil ? "music.note.list" : "waveform")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(12).background(Ink.card, in: RoundedRectangle(cornerRadius: 11))
                    }.buttonStyle(.plain)
                }
            }
        }
    }
}

struct WorkspaceCourseRow: View {
    @Environment(\.studioLanguage) private var l
    let course: TwinCourse
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(course.title.text(l)).font(.headline)
                    Text((course.practiceStyle ?? .guided).title(l) + " · " + l("Goal \(course.goal)%", "达标目标 \(course.goal)%", "목표 \(course.goal)%")).font(.caption).foregroundStyle(Ink.muted)
                }
                Spacer(); Image(systemName: "chevron.right").font(.caption)
            }.padding(13).background(Ink.card, in: RoundedRectangle(cornerRadius: 12)).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

struct PlaceDemonstration: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    let lesson: Lesson
    @State private var editing = false
    @State private var destination: TwinCourse?
    var body: some View {
        if editing { CourseEditor(original: destination, adding: lesson) }
        else {
            SheetCanvas {
                SheetHeader(section: l("Demonstration library", "示范库", "시범 보관함"))
                Text(lesson.title.text(l)).font(.editorial(32))
                Text(l("Your demonstration is saved. Choose a course for it.", "示范已存好。请选择要编入的课程。", "시범을 저장했어요. 담을 코스를 선택하세요.")).foregroundStyle(Ink.muted)
                StudioButton(title: l("Use in a new course", "用于新课程", "새 코스에 담기"), icon: "plus") { destination = nil; editing = true }
                ForEach(store.personalCourses.filter { $0.receivedFrom == nil }) { course in
                    WorkspaceCourseRow(course: course) {
                        var copy = course
                        copy.teacher = store.teacher(for: course)
                        destination = copy; editing = true
                    }.disabled(course.lessons.count >= 32 && !course.lessons.contains(lesson))
                }
            }
        }
    }
}

struct AssignmentFiles: View {
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    let teacher: Bool
    let open: (StudioSheet) -> Void
    @State private var importing = false
    @State private var error = false
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            StudioButton(title: teacher ? l("Import a student review", "导入学生作业结果", "학생 제출 파일 가져오기") : l("Open an assignment", "打开老师的作业", "받은 과제 열기"),
                         icon: "square.and.arrow.down", filled: false) { importing = true }
            if error { Text(l("Choose a matching Fretroom file. For a student review, its course must already be in the library.", "请使用相应的 Fretroom 文件。接收讲评前，需要先有对应的课程。", "올바른 Fretroom 파일을 선택하세요. 학생 피드백을 받으려면 해당 코스가 필요해요.")).font(.footnote).foregroundStyle(Ink.clay) }
            if teacher {
                let courses = store.courses.filter { course in
                    !store.returns(for: course).isEmpty && !store.courses.contains { $0.id == course.receivedFrom }
                }
                if courses.isEmpty { Text(l("Student reviews appear here when you open a returned assignment.", "打开学生交回的作业文件后，这里会按课程显示讲评。", "학생이 제출한 파일을 열면 코스별 피드백이 여기에 표시돼요.")).font(.subheadline).foregroundStyle(Ink.muted) }
                ForEach(courses) { course in WorkspaceCourseRow(course: course) { open(.course(course)) } }
            } else {
                ForEach(store.personalCourses.filter { $0.receivedFrom != nil }) { course in WorkspaceCourseRow(course: course) { open(.course(course)) } }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: teacher ? [.fretroomReview] : [.fretroomCourse, .json]) { outcome in
            do { let course = try store.openFile(outcome.get()); error = false; open(.course(course)) }
            catch { if (error as NSError).code != NSUserCancelledError { self.error = true } }
        }
    }
}
