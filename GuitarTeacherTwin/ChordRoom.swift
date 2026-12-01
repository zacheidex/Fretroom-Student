import SwiftUI

struct ChordDrill {
    let targets: [OpenChord]
    private(set) var attempts: [ChordAttempt] = []
    private(set) var position = 0
    private var sustained: OpenChord?
    private var quiet = 0

    init(targets: [OpenChord]) { self.targets = targets }

    var target: OpenChord? { targets.indices.contains(position) ? targets[position] : nil }

    mutating func hear(_ frame: ChordFrame) {
        if frame.level < 0.002 {
            quiet += 1
            if quiet >= 2 { sustained = nil }
            return
        }
        quiet = 0
        guard let heard = frame.chord, let target, sustained != heard else { return }
        attempts.append(ChordAttempt(target: target, heard: heard))
        sustained = heard
        if target == heard { position += 1 }
    }
}

struct ChordRoom: View {
    @Environment(StudioAudio.self) private var audio
    @Environment(StudioLibrary.self) private var store
    @Environment(\.studioLanguage) private var l
    @State private var shape = OpenChord.C
    @State private var selected = 0
    @State private var drill: ChordDrill?
    @State private var report: ChordPractice?
    @State private var lastHeard: OpenChord?
    let assignment: [OpenChord]?
    let courseID: String?
    static let changes: [[OpenChord]] = [[.C, .G, .Am, .Em], [.A, .D, .E, .A], [.Dm, .Am, .E, .Am]]
    init(assignment: [OpenChord]? = nil, courseID: String? = nil) {
        self.assignment = assignment
        self.courseID = courseID
    }

    private var sequence: [OpenChord] { assignment ?? Self.changes[selected] }
    private var displayed: OpenChord { drill?.target ?? shape }
    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Practice tools", "练琴工具", "연습 도구"))
            Text(l("Chord changes", "和弦转换", "코드 전환")).font(.editorial(36))
            if let report {
                Panel(tint: Ink.sage) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(l("Chord review", "和弦讲评", "코드 피드백")).font(.headline)
                        Text(l("\(report.correct) of \(report.attempts.count) strums matched", "\(report.attempts.count) 次识别中有 \(report.correct) 次与目标相符", "\(report.attempts.count)번 중 \(report.correct)번 일치")).font(.editorial(24))
                        ForEach(Array(report.attempts.enumerated()), id: \.offset) { _, attempt in
                            Label(attempt.target.rawValue + "  ·  " + l("heard ", "听到 ", "감지 ") + attempt.heard.rawValue,
                                  systemImage: attempt.target == attempt.heard ? "checkmark.circle" : "arrow.triangle.2.circlepath")
                                .font(.footnote)
                        }
                    }
                }
                StudioButton(title: l("Practice again", "重新练习", "다시 연습"), icon: "repeat") { self.report = nil }
            } else {
                if !audio.isInput && drill == nil {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(OpenChord.allCases) { chord in
                                Button(chord.rawValue) { shape = chord; audio.stop() }
                                    .buttonStyle(.plain).font(.meter(14)).padding(9)
                                    .background(shape == chord ? Ink.sage : Ink.card, in: Capsule())
                            }
                        }
                    }.scrollIndicators(.hidden)
                }
                Panel(tint: Ink.sage.opacity(0.65)) {
                    HStack(spacing: 18) {
                        ChordDiagram(chord: displayed).frame(width: 113, height: 115)
                        VStack(alignment: .leading, spacing: 6) {
                            Kicker(text: drill == nil ? l("Open voicing", "开放和弦指型", "오픈 보이싱") : l("Play next", "请弹", "다음 코드"))
                            Text(displayed.rawValue).font(.editorial(49))
                            if let heard = lastHeard {
                                Text(l("Heard ", "听到 ", "감지 ") + heard.rawValue).font(.subheadline.weight(.semibold))
                            } else {
                                Text(l("Low E → high E", "六弦 → 一弦", "6번 줄 → 1번 줄")).font(.caption).foregroundStyle(Ink.muted)
                            }
                        }
                    }
                }
                if let drill {
                    Text("\(drill.position) / \(drill.targets.count)  ·  " + drill.targets.map(\.rawValue).joined(separator: " → ")).font(.subheadline)
                    Text(l("Strum once and let the chord ring. Mute between repeated chords.", "每次扫弦后让和弦响一会儿。连续弹同一和弦时，中间请止音。", "한 번 스트럼하고 코드를 울리세요. 같은 코드는 사이에 뮤트해 주세요.")).font(.footnote).foregroundStyle(Ink.muted)
                    StudioButton(title: l("Finish chord practice", "结束和弦练习", "코드 연습 마치기"), icon: "stop.fill") { finish() }
                } else {
                    StudioButton(title: audio.isOutput ? l("Stop example", "停止示范", "시범 정지") : l("Hear ", "听示范 · ", "시범 듣기 · ") + displayed.rawValue,
                                 icon: "speaker.wave.2", filled: false) {
                        if audio.isOutput { audio.stop() } else { audio.play(.strum(displayed)) }
                    }
                    if assignment == nil {
                        Picker(l("Progression", "和弦进行", "코드 진행"), selection: $selected) {
                            ForEach(Self.changes.indices, id: \.self) { i in Text(Self.changes[i].map(\.rawValue).joined(separator: " – ")).tag(i) }
                        }
                    } else { Text(sequence.map(\.rawValue).joined(separator: " → ")).font(.headline) }
                    StudioButton(title: l("Practice progression", "跟练和弦进行", "코드 진행 연습"), icon: "mic.fill") { begin() }
                        .accessibilityIdentifier("startChords")
                }
            }
            AudioNotice()
        }
        .onChange(of: audio.mode) { _, mode in
            if mode == .idle, drill != nil { finish() }
        }
        .onDisappear { audio.stop() }
    }

    private func begin() {
        drill = ChordDrill(targets: sequence)
        lastHeard = nil
        audio.listenForChords { frame in
            guard var current = drill else { return }
            current.hear(frame)
            if let chord = frame.chord { lastHeard = chord }
            drill = current
            if current.target == nil { finish() }
        }
    }
    private func finish() {
        let attempts = drill?.attempts ?? []
        audio.stop()
        drill = nil
        lastHeard = nil
        if !attempts.isEmpty {
            let take = ChordPractice(attempts: attempts, courseID: courseID)
            store.saveChord(take)
            report = take
        }
    }
}

struct ChordDiagram: View {
    let chord: OpenChord
    var body: some View {
        Canvas { context, size in
            let dx = (size.width - 20) / 5, dy = (size.height - 26) / 4
            for i in 0...5 {
                let x = 10 + CGFloat(i) * dx
                var line = Path()
                line.move(to: CGPoint(x: x, y: 17))
                line.addLine(to: CGPoint(x: x, y: 17 + 4 * dy))
                context.stroke(line, with: .color(Ink.muted), lineWidth: 1)
                let fret = chord.frets[i]
                if fret > 0 {
                    let y = 17 + (CGFloat(fret) - 0.5) * dy
                    context.fill(Path(ellipseIn: CGRect(x: x - 5, y: y - 5, width: 10, height: 10)), with: .color(Ink.forest))
                } else {
                    context.draw(Text(fret < 0 ? "×" : "○").font(.meter(12)).foregroundColor(Ink.main), at: CGPoint(x: x, y: 7))
                }
            }
            for j in 0...4 {
                let y = 17 + CGFloat(j) * dy
                var line = Path()
                line.move(to: CGPoint(x: 10, y: y)); line.addLine(to: CGPoint(x: size.width - 10, y: y))
                context.stroke(line, with: .color(Ink.muted), lineWidth: j == 0 ? 3 : 0.8)
            }
        }.accessibilityLabel(chord.rawValue + " " + chord.frets.map { $0 < 0 ? "×" : String($0) }.joined(separator: ", "))
    }
}
