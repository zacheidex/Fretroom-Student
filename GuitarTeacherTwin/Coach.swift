import Foundation

enum Coach {
    static func fingering(_ midi: Int, _ l: AppLanguage) -> String {
        guard let p = Guitar.position(midi) else { return Guitar.name(midi) }
        if p.fret == 0 { return l("String \(p.string) · open", "\(p.string) 弦 · 空弦", "\(p.string)번 줄 · 개방현") }
        return l("String \(p.string) · fret \(p.fret)", "\(p.string) 弦 · \(p.fret) 品", "\(p.string)번 줄 · \(p.fret)프렛")
    }

    static func pitchLabel(_ row: NoteReview, _ l: AppLanguage) -> String {
        guard let hit = row.played, let cents = row.cents else { return l("Missed", "漏弹", "누락") }
        if hit.note != row.target.midi {
            let heard = Guitar.name(hit.note)
            return l("Heard \(heard)", "听到 \(heard)", "감지된 음 \(heard)")
        }
        if row.pitchOK { return l("In tune", "音高准确", "음정 정확") }
        return cents > 0 ? l("\(cents)¢ sharp", "偏高 \(cents) 音分", "\(cents)센트 높음")
                         : l("\(-cents)¢ flat", "偏低 \(-cents) 音分", "\(-cents)센트 낮음")
    }

    static func timingLabel(_ row: NoteReview, _ l: AppLanguage) -> String? {
        guard let error = row.timingError else { return nil }
        if row.timeOK { return l("On beat", "踩点准确", "박자 정확") }
        let ms = Int((abs(error) * 1000).rounded())
        return error < 0 ? l("\(ms) ms early", "早了 \(ms) 毫秒", "\(ms)ms 빠름")
                         : l("\(ms) ms late", "晚了 \(ms) 毫秒", "\(ms)ms 늦음")
    }

    static func advice(_ a: Assessment, _ l: AppLanguage) -> String {
        if let r = a.rows.first(where: { $0.played != nil && !$0.pitchOK }), let hit = r.played {
            let wanted = Guitar.name(r.target.midi), heard = Guitar.name(hit.note), n = r.id + 1
            if hit.note != r.target.midi {
                let spot = fingering(r.target.midi, l)
                return l("On note \(n), I heard \(heard). Try \(wanted) here: \(spot). Play that note alone, then join it to the one before it.",
                         "第 \(n) 个音听到的是 \(heard)，目标是 \(wanted)。试试\(spot)，先单独弹准，再连上前一个音。",
                         "\(n)번째 음에서 \(heard)가 들렸어요. 목표는 \(wanted)예요. \(spot)에서 한 음씩 확인한 뒤 앞 음과 이어 보세요.")
            }
            return l("Your \(wanted) on note \(n) was slightly out of tune. Check the open string in the tuner, then fret gently and try again.",
                     "第 \(n) 个音 \(wanted) 的音准有些偏差。先用调音器检查空弦，再轻按琴弦重试。",
                     "\(n)번째 \(wanted)의 음정이 조금 벗어났어요. 튜너로 개방현을 확인하고 줄을 가볍게 눌러 다시 쳐 보세요.")
        }
        if let r = a.rows.first(where: { $0.played == nil }) {
            let note = Guitar.name(r.target.midi), n = r.id + 1
            return l("I missed note \(n), \(note). Slow the phrase down and give that string a clear attack.",
                     "第 \(n) 个音 \(note) 没有听清。把速度放慢，再清楚地拨响那根弦。",
                     "\(n)번째 음 \(note)가 들리지 않았어요. 속도를 낮추고 그 줄을 또렷하게 튕겨 보세요.")
        }
        if let r = a.rows.dropFirst().first(where: { !$0.timeOK }), let timing = timingLabel(r, l) {
            return l("Note \(r.id + 1) landed \(timing). Tap the beat while you listen to the example, then play it at a slower tempo.",
                     "第 \(r.id + 1) 个音\(timing)。听示范时先用脚打拍，再放慢速度重弹。", "\(r.id + 1)번째 음의 타이밍은 ‘\(timing)’이었어요. 시범을 들으며 박자를 짚고 조금 느리게 다시 연주하세요.")
        }
        if a.extras > 0 {
            return l("The target notes are there. I heard \(a.extras) extra attacks. Mute the previous string before picking the next.",
                     "目标音都弹到了，还听到 \(a.extras) 次额外的拨弦。拨下一根弦前，先止住上一根弦。",
                     "목표 음은 모두 연주했어요. 추가 어택이 \(a.extras)번 들렸어요. 다음 줄을 치기 전에 앞줄을 뮤트해 보세요.")
        }
        return l("Every note landed in tune and on the beat. Try the phrase a little faster while keeping the same spacing.",
                 "每个音的音高和落点都很稳。保持这样的间隔，试着稍微加快速度。", "모든 음의 음정과 박자가 안정적이었어요. 같은 간격을 유지하며 조금 더 빠르게 연주해 보세요.")
    }
}
