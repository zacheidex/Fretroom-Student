import SwiftUI
import UniformTypeIdentifiers
#if os(iOS) || os(visionOS)
import UIKit
#endif

struct AudioNotice: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioAudio.self) private var audio
    @Environment(\.openURL) private var openURL

    var body: some View {
        if let issue = audio.issue {
            Panel(tint: Ink.sand.opacity(0.65)) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(issue.message(l), systemImage: "ear").font(.footnote).fixedSize(horizontal: false, vertical: true)
                    if issue == .denied {
                        Button(l("Open Settings", "打开系统设置", "설정 열기")) {
                            #if os(macOS)
                            let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")
                            #else
                            let url = URL(string: UIApplication.openSettingsURLString)
                            #endif
                            if let url { openURL(url) }
                        }.buttonStyle(.plain).font(.footnote.weight(.bold))
                    }
                }
            }.accessibilityIdentifier("audioNotice")
        }
    }
}

struct InputMeter: View {
    @Environment(StudioAudio.self) private var audio
    @Environment(\.studioLanguage) private var l
    var body: some View {
        let level = min(1, max(0, ((20 * log10(max(0.00001, audio.frame?.level ?? 0))) + 62) / 54))
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<8, id: \.self) { i in
                Capsule().fill(Double(i + 1) <= level * 8 ? Ink.forest : Ink.line)
                    .frame(width: 3, height: CGFloat(4 + 2 * i))
            }
        }.accessibilityLabel(l("Input level", "输入电平", "입력 레벨")).accessibilityValue("\(Int(level * 100))%")
    }
}

struct TempoControl: View {
    @Environment(\.studioLanguage) private var l
    @Binding var bpm: Int
    let range: ClosedRange<Int>
    var body: some View {
        Panel {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(l("Tempo", "速度", "템포"), systemImage: "metronome").font(.subheadline.weight(.medium))
                    Spacer()
                    Text("\(bpm) BPM").font(.meter(15))
                }
                HStack {
                    step(-1)
                    Slider(value: Binding(get: { Double(bpm) }, set: { bpm = Int($0.rounded()) }),
                           in: Double(range.lowerBound)...Double(range.upperBound), step: 1).tint(Ink.forest)
                        .accessibilityLabel(l("Tempo", "速度", "템포"))
                    step(1)
                }
            }
        }
    }

    private func step(_ add: Int) -> some View {
        Button { bpm = min(range.upperBound, max(range.lowerBound, bpm + add)) } label: {
            Image(systemName: add > 0 ? "plus" : "minus").font(.caption.weight(.semibold))
                .frame(width: 31, height: 32).background(Ink.sage.opacity(0.6), in: Circle())
        }.buttonStyle(.plain)
        .accessibilityLabel(add > 0 ? l("Increase tempo", "加速", "템포 올리기") : l("Decrease tempo", "减速", "템포 내리기"))
    }
}

struct BeatLights: View {
    let bpm: Int
    let origin: Date
    var body: some View {
        TimelineView(.periodic(from: origin, by: 0.065)) { tick in
            let beat = max(0, Int(tick.date.timeIntervalSince(origin) * Double(bpm) / 60)) % 4
            HStack(spacing: 5) {
                ForEach(0..<4) { i in Capsule().fill(i == beat ? Ink.forest : Ink.line).frame(width: i == 0 ? 22 : 12, height: 5) }
            }
        }.accessibilityHidden(true)
    }
}

struct TunerView: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioAudio.self) private var audio
    @State private var selected: Int?
    private var frequency: Double? { audio.frame?.frequency }
    private var target: Int {
        if let selected { return selected }
        guard let frequency else { return Guitar.strings[0] }
        let midi = Guitar.midi(frequency)
        return Guitar.strings.min { abs(Double($0) - midi) < abs(Double($1) - midi) } ?? Guitar.strings[0]
    }
    private var cents: Int? { frequency.map { Int(((Guitar.midi($0) - Double(target)) * 100).rounded()) } }

    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Practice tools", "练琴工具", "연습 도구"))
            VStack(alignment: .leading, spacing: 5) {
                Text(l("Guitar tuner", "吉他调音器", "기타 튜너")).font(.editorial(37))
                Text(l("Standard tuning · A4 = 440 Hz", "标准调弦 · A4 = 440 Hz", "표준 튜닝 · A4 = 440 Hz")).font(.subheadline).foregroundStyle(Ink.muted)
            }
            Panel(tint: Ink.sage.opacity(0.7), padding: 21) {
                VStack(spacing: 10) {
                    HStack {
                        Kicker(text: selected == nil ? l("Auto string", "自动识弦", "자동 현 감지") : l("Target string", "目标弦", "목표 현"))
                        Spacer()
                        if audio.mode == .listening { InputMeter() }
                    }
                    Text(frequency == nil && selected == nil ? "—" : Guitar.name(target)).font(.editorial(64))
                    Text(frequency.map { String(format: "%.1f Hz", $0) } ?? l("Pluck one open string", "请拨响一根空弦", "개방현 한 줄을 튕기세요")).font(.subheadline)
                    TuningGauge(cents: cents).frame(height: 49)
                    Text(status).font(.subheadline.weight(.semibold)).foregroundStyle(Ink.forest)
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(title: l("Strings", "琴弦", "기타 줄"))
                HStack(spacing: 5) {
                    chip(nil, label: l("Auto", "自动", "자동"))
                    ForEach(Guitar.strings, id: \.self) { p in chip(p, label: Guitar.name(p)) }
                }
            }
            StudioButton(title: audio.isInput ? l("Stop listening", "停止监听", "듣기 중지") : l("Start tuning", "开始调音", "튜닝 시작"),
                         icon: audio.isInput ? "stop.fill" : "mic.fill") {
                if audio.isInput { audio.stop() } else { audio.listen() }
            }.accessibilityIdentifier("startTuning")
            StudioButton(title: audio.isOutput ? l("Stop reference", "停止参考音", "기준음 정지") :
                            l("Hear \(Guitar.name(target)) reference", "听 \(Guitar.name(target)) 参考音", "\(Guitar.name(target)) 기준음 듣기"),
                         icon: "speaker.wave.2", filled: false) {
                if audio.isOutput { audio.stop() }
                else { let pitch = target; audio.play(.reference(pitch)) }
            }
            AudioNotice()
        }.onDisappear { audio.stop() }
    }

    private var status: String {
        guard let cents else { return audio.isInput ? l("Listening…", "正在听…", "듣는 중…") : l("Microphone off", "麦克风已关闭", "마이크 꺼짐") }
        if abs(cents) <= 5 { return l("In tune", "音准准确", "조율 완료") }
        return cents < 0 ? l("Tune up · \(-cents)¢ flat", "调高 · 偏低 \(-cents) 音分", "높이세요 · \(-cents)센트 낮음") :
                           l("Tune down · \(cents)¢ sharp", "调低 · 偏高 \(cents) 音分", "낮추세요 · \(cents)센트 높음")
    }

    private func chip(_ p: Int?, label: String) -> some View {
        Button { selected = p; if audio.isOutput { audio.stop() } } label: {
            Text(label).font(.meter(12)).frame(maxWidth: .infinity, minHeight: 39)
                .background(selected == p ? Ink.forest : Ink.card, in: RoundedRectangle(cornerRadius: 8))
                .foregroundStyle(selected == p ? Ink.card : Ink.main)
        }.buttonStyle(.plain).accessibilityAddTraits(selected == p ? .isSelected : [])
    }
}

struct TuningGauge: View {
    let cents: Int?
    var body: some View {
        Canvas { c, size in
            let w = size.width, y = size.height * 0.72
            for i in -10...10 {
                let x = w * (0.5 + CGFloat(i) * 0.045)
                var p = Path()
                p.move(to: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x, y: y - (i.isMultiple(of: 5) ? 17 : 8)))
                c.stroke(p, with: .color(i == 0 ? Ink.forest : Ink.muted.opacity(0.6)), lineWidth: i == 0 ? 2 : 1)
            }
            if let cents {
                let x = w * (0.5 + CGFloat(min(50, max(-50, cents))) * 0.009)
                var p = Path()
                p.move(to: CGPoint(x: x, y: y - 24)); p.addLine(to: CGPoint(x: x, y: y + 5))
                c.stroke(p, with: .color(Ink.clay), style: StrokeStyle(lineWidth: 3, lineCap: .round))
            }
        }.accessibilityHidden(true)
    }
}

struct MetronomeView: View {
    @Environment(\.studioLanguage) private var l
    @Environment(StudioAudio.self) private var audio
    @AppStorage("studio.metronomeTempo") private var bpm = 72
    @AppStorage("studio.beats") private var beats = 4
    @State private var taps: [TimeInterval] = []

    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Practice tools", "练琴工具", "연습 도구"))
            Text(l("Metronome", "节拍器", "메트로놈")).font(.editorial(37))
            Panel(tint: Ink.sand.opacity(0.7), padding: 21) {
                VStack(spacing: 10) {
                    InstrumentDrawing(kind: .tempo).frame(width: 90, height: 60)
                    HStack(alignment: .lastTextBaseline, spacing: 6) {
                        Text("\(bpm)").font(.editorial(60))
                        Text(verbatim: "BPM").font(.meter(12))
                    }
                    TimelineView(.periodic(from: .now, by: 0.055)) { _ in
                        let active = audio.mode == .playing ? Int(audio.playbackTime * Double(bpm) / 60) % max(1, beats) : -1
                        HStack(spacing: 8) {
                            ForEach(0..<beats, id: \.self) { i in
                                Circle().fill(i == active ? Ink.clay : Ink.card).frame(width: i == 0 ? 15 : 11, height: i == 0 ? 15 : 11)
                                    .overlay(Circle().strokeBorder(Ink.clay.opacity(0.45)))
                            }
                        }
                    }.accessibilityHidden(true)
                }.frame(maxWidth: .infinity)
            }
            TempoControl(bpm: $bpm, range: 30...240)
            HStack {
                Text(l("Beats per bar", "每小节拍数", "마디당 박자")).font(.subheadline.weight(.medium))
                Spacer()
                Picker(l("Beats per bar", "每小节拍数", "마디당 박자"), selection: $beats) {
                    ForEach([2, 3, 4, 6], id: \.self) { n in Text("\(n)").tag(n) }
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth: 170)
            }
            HStack(spacing: 9) {
                StudioButton(title: l("Tap tempo", "点按测速", "탭 템포"), icon: "hand.tap", filled: false) { tapTempo() }
                StudioButton(title: audio.isOutput ? l("Stop", "停止", "정지") : l("Start", "开始", "시작"),
                             icon: audio.isOutput ? "stop.fill" : "play.fill") {
                    if audio.isOutput { audio.stop() } else { play() }
                }.accessibilityIdentifier("toggleMetronome")
            }
            AudioNotice()
        }
        .onChange(of: bpm) { _, _ in if audio.isOutput { play() } }
        .onChange(of: beats) { _, _ in if audio.isOutput { play() } }
        .onDisappear { audio.stop() }
    }

    private func play() { audio.play(.clicks(bpm: bpm, beats: beats)) }
    private func tapTempo() {
        let t = ProcessInfo.processInfo.systemUptime
        if let last = taps.last, t - last > 2.2 { taps.removeAll() }
        taps.append(t)
        taps = Array(taps.suffix(5))
        if taps.count >= 2 {
            let interval = (t - taps[0]) / Double(taps.count - 1)
            if interval >= 0.2 { bpm = min(240, max(30, Int((60 / interval).rounded()))) }
        }
    }
}

struct CaptureView: View {
    var onSaved: ((Lesson) -> Void)? = nil
    @Environment(\.studioLanguage) private var l
    @Environment(\.dismiss) private var dismiss
    @Environment(StudioAudio.self) private var audio
    @Environment(StudioLibrary.self) private var store
    @State private var events: [Pluck] = []
    @State private var source = DemoRecording()
    @State private var sourceID = UUID()
    @State private var first = 1
    @State private var last: Int?
    @State private var selectedIndex: Int?
    @State private var correctedPitches: [Int: Int] = [:]
    @State private var nextUnselectedTime: Double?
    @State private var name = ""
    @State private var instruction = ""
    @State private var bpm = 60
    @State private var includeOriginal = false
    @State private var importing = false
    @State private var invalid = false
    @State private var clipError = false
    @State private var rendered: (Selection, Data)?

    private struct Selection: Hashable {
        let source: UUID
        let first: Int
        let last: Int
    }
    private var finalNote: Int { min(last ?? events.count, events.count) }
    private var selection: Selection? {
        guard !audio.isInput, audio.mode != .analyzing, finalNote >= first + 1 else { return nil }
        return Selection(source: sourceID, first: first, last: finalNote)
    }
    private var chosen: [Pluck] {
        guard let selection else { return [] }
        return ((selection.first - 1)..<selection.last).map { index in
            let hit = events[index]
            guard let midi = correctedPitches[index] else { return hit }
            return Pluck(pitch: Double(midi), time: hit.time, level: hit.level)
        }
    }
    private var original: Data? {
        guard let rendered, selection == rendered.0 else { return nil }
        return rendered.1
    }

    var body: some View {
        SheetCanvas {
            SheetHeader(section: l("Demonstration library", "示范库", "시범 보관함"))
            VStack(alignment: .leading, spacing: 7) {
                Text(l("Teach a phrase", "录制示范乐句", "시범 프레이즈 만들기")).font(.editorial(33))
                Text(l("Play 2–32 single notes or import up to 60 seconds. Listen back and choose what your students will hear.",
                       "弹 2 至 32 个单音，或导入 60 秒以内的录音。试听后，选好要给学生听的片段。",
                       "단음 2~32개를 연주하거나 60초 이내 녹음을 가져오세요. 들어 보고 학생에게 들려줄 부분을 고르세요."))
                    .font(.subheadline).foregroundStyle(Ink.muted)
            }
            Panel {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Kicker(text: l("Captured notes", "已识别音符", "감지된 음표")); Spacer()
                        if audio.mode == .listening { InputMeter() }
                        Text("\(events.count) / 32").font(.meter(12))
                    }
                    let displayed = selection == nil ? events : chosen
                    if let start = displayed.first?.time {
                        NoteStrip(notes: displayed.map { ScoreNote(midi: $0.note, beat: ($0.time - start) * Double(bpm) / 60) },
                                  highlight: audio.isInput ? displayed.indices.last : selectedIndex.map { $0 - first + 1 },
                                  select: selection == nil ? nil : { selectedIndex = first - 1 + $0 })
                        if selection != nil {
                            if let index = selectedIndex, ((first - 1)..<finalNote).contains(index) {
                                let midi = correctedPitches[index] ?? events[index].note
                                Stepper(l("Note \(index + 1) · \(Guitar.name(midi))", "第 \(index + 1) 音 · \(Guitar.name(midi))", "\(index + 1)번째 음 · \(Guitar.name(midi))"),
                                        value: Binding(get: { midi }, set: { value in
                                            if audio.isOutput { audio.stop() }
                                            correctedPitches[index] = value == events[index].note ? nil : value
                                        }), in: 36...88).font(.subheadline).accessibilityIdentifier("demoPitch")
                                if correctedPitches[index] != nil {
                                    Button(l("Restore detected pitch", "还原识别音高", "감지된 음으로 복원")) { audio.stop(); correctedPitches[index] = nil }.font(.footnote)
                                }
                            } else {
                                Text(l("Tap a note to correct its pitch.", "点选音符可以校正识别的音高。", "음표를 눌러 인식된 음높이를 고칠 수 있어요.")).font(.footnote).foregroundStyle(Ink.muted)
                            }
                        }
                    } else { Text("—").font(.editorial(32)).foregroundStyle(Ink.muted) }
                }
            }
            StudioButton(title: audio.isInput ? l("Finish capture", "结束录制", "녹음 마치기") :
                            events.isEmpty ? l("Start capture", "开始录制", "녹음 시작") : l("Record again", "重新录制", "다시 녹음"),
                         icon: audio.isInput ? "stop.fill" : "mic.fill") {
                if audio.isInput { audio.stop() }
                else {
                    resetRecording()
                    audio.listen(demonstration: source) { frame in
                        guard let hit = frame.attack, events.count < 32 else { return }
                        events.append(hit)
                    }
                }
            }.disabled(audio.mode == .analyzing)
            if !audio.isInput {
                Button { audio.stop(); importing = true } label: {
                    Label(l("Use an audio file", "从录音导入", "오디오 파일 사용"), systemImage: "folder").font(.footnote.weight(.medium))
                }.buttonStyle(.plain).disabled(audio.mode == .analyzing)
                if events.isEmpty, audio.mode != .analyzing,
                   let url = Bundle.main.url(forResource: "OpenStringCall", withExtension: "wav") {
                    Button(l("Try editing a sample phrase", "用示例乐句体验剪辑", "샘플 프레이즈로 편집 체험")) {
                        loadRecording(url, sample: true)
                    }.font(.footnote).accessibilityIdentifier("editSample")
                }
                if audio.mode == .analyzing { ProgressView(l("Analyzing recording…", "正在分析录音…", "녹음 분석 중…")) }
                if selection != nil { editPhrase }
                if events.count == 1, audio.mode == .idle {
                    Text(l("One note was detected. Play at least two separate notes to make a lesson.", "只识别到一个音。请至少弹两个分开的音来制作课节。", "한 음을 인식했어요. 레슨을 만들려면 두 음 이상을 따로 연주하세요.")).font(.footnote).foregroundStyle(Ink.muted)
                }
            }
            AudioNotice()
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { result in
            if case .success(let url) = result {
                loadRecording(url)
            } else if case .failure(let error) = result, (error as NSError).code != NSUserCancelledError { audio.issue = .file }
        }
        .task(id: events.count == 32 && audio.mode == .listening) {
            guard events.count == 32, audio.mode == .listening else { return }
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            if audio.mode == .listening { audio.stop() }
        }
        .task(id: audio.mode) {
            guard audio.mode == .listening else { return }
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            if audio.mode == .listening { audio.stop() }
        }
        .task(id: selection) {
            guard let key = selection, rendered?.0 != key else { return }
            clipError = false
            let buffer = source
            let start = max(0, events[key.first - 1].time - 0.03)
            let end = (events.indices.contains(key.last) ? events[key.last].time : nextUnselectedTime).map { max(start, $0 - 0.012) }
            do {
                let data = try await Task.detached { try buffer.encoded(from: start, until: end) }.value
                guard !Task.isCancelled, key == selection else { return }
                rendered = (key, data)
            } catch { if !Task.isCancelled { clipError = true } }
        }
        .onDisappear { audio.stop() }
    }

    private var editPhrase: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(l("Review your demonstration", "检查示范", "시범 확인")).font(.headline)
            if events.count > 2 {
                Stepper(l("First note · \(first)", "起始音 · 第 \(first) 音", "시작 음 · \(first)"), value: $first, in: 1...(finalNote - 1))
                Stepper(l("Last note · \(finalNote)", "结束音 · 第 \(finalNote) 音", "마지막 음 · \(finalNote)"),
                        value: Binding(get: { finalNote }, set: { last = $0 }), in: (first + 1)...events.count)
            }
            if audio.isOutput {
                StudioButton(title: l("Stop preview", "停止试听", "미리 듣기 정지"), icon: "stop.fill", filled: false) { audio.stop() }
            } else {
                HStack {
                    StudioButton(title: l("Original recording", "试听原声", "원음 듣기"), icon: "waveform", filled: false) {
                        if let original { audio.playRecording(original) }
                    }.disabled(original == nil)
                    StudioButton(title: l("Detected notes", "试听识别结果", "인식된 음 듣기"), icon: "music.note", filled: false) {
                        let start = chosen.first?.time ?? 0
                        audio.play(.phrase(chosen.map { Pluck(pitch: $0.pitch, time: $0.time - start, level: $0.level) }))
                    }
                }
            }
            if clipError { Text(l("Original audio is unavailable. You can save the detected notes.", "原声暂不可用，仍可保存识别到的音符。", "원음을 사용할 수 없어요. 인식된 음은 저장할 수 있어요.")).font(.footnote).foregroundStyle(Ink.clay) }
            Toggle(l("Include original audio with the lesson", "随课保存和分享这段原声", "레슨에 원음 포함"), isOn: $includeOriginal).accessibilityIdentifier("includeOriginal")
            Stepper(l("Performance tempo · \(bpm) BPM", "示范速度 · \(bpm) BPM", "연주 빠르기 · \(bpm) BPM"), value: $bpm, in: 40...160)
            TextField(l("Phrase name", "乐句名称", "프레이즈 이름"), text: $name).textFieldStyle(.roundedBorder).accessibilityIdentifier("phraseName")
            TextField(l("Teaching note (optional)", "给学生的提示（选填）", "지도 메모 (선택)"), text: $instruction, axis: .vertical).textFieldStyle(.roundedBorder)
            StudioButton(title: l("Save to lessons", "存入课程库", "레슨에 저장"), icon: "checkmark") {
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard var phrase = Lesson.captured(name: title, events: chosen, bpm: bpm, cue: instruction.trimmingCharacters(in: .whitespacesAndNewlines)) else { invalid = true; return }
                let data = includeOriginal ? original : nil
                if let data { phrase.recordingID = DemoRecording.id(for: data) }
                if store.save(phrase, audio: data) { onSaved?(phrase); dismiss() }
            }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 100 || instruction.count > 400 || (includeOriginal && original == nil))
            if invalid { Text(l("Capture a phrase within the guitar’s range.", "请在吉他音域内重新录一段。", "기타 음역에 맞춰 녹음하세요.")).font(.footnote) }
        }.font(.subheadline)
        .onChange(of: first) { if audio.isOutput { audio.stop() } }
        .onChange(of: finalNote) { if audio.isOutput { audio.stop() } }
    }
    private func resetRecording() {
        source = DemoRecording(); sourceID = UUID(); rendered = nil
        events = []; first = 1; last = nil; selectedIndex = nil; correctedPitches = [:]
        nextUnselectedTime = nil; invalid = false; clipError = false; includeOriginal = false
    }
    private func loadRecording(_ url: URL, sample: Bool = false) {
        let replacement = DemoRecording()
        audio.analyze(url, demonstration: replacement) { notes in
            resetRecording()
            source = replacement
            events = Array(notes.prefix(32))
            nextUnselectedTime = notes.dropFirst(32).first?.time
            if sample { name = l("Open-string call (sample)", "空弦应答（示例）", "개방현 부르기 (샘플)"); bpm = 60 }
        }
    }
}
