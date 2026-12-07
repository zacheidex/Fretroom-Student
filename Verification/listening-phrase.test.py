"""End-to-end score comparison on independently specified guitar phrases and omissions."""
import sys
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np
import soundfile as sf

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"Tools"))
from listening_coach import evidence, full_evidence, performance_overview

# First eight bars of the study, followed as a melody over three-string arpeggios.
MELODY=[71,71,71,71,69,67,67,66,64,64,67,71,76,76,76,76,74,72,72,71,69,69,71,72]


def render(path, notes, gaps, *, start=.35, changes=None, omitted=(), arpeggio=True):
    strings,rate=sf.read(ROOT/"GuitarTeacherTwin/AudioResources/SteelStrings.wav")
    roots=np.array([40,45,50,55,59,64])
    times=start+np.r_[0,np.cumsum(gaps[:-1])]
    audio=np.zeros(int((times[-1]+1.6)*rate))
    def pluck(t,midi,gain,length):
        k=int(np.argmin(abs(roots-midi)))
        sample=strings[2*rate*k:2*rate*(k+1)]
        ratio=2**((midi-roots[k])/12)
        n=min(round(length*rate),int((len(sample)-1)/ratio))
        tone=np.interp(np.arange(n)*ratio,np.arange(len(sample)),sample)*gain
        fade=min(350,n)
        tone[-fade:]*=np.linspace(1,0,fade)
        i=round(t*rate);audio[i:i+n]+=tone
    for i,(t,note,beat) in enumerate(zip(times,notes,gaps)):
        if i not in omitted:pluck(t,(changes or {}).get(i,note),.72,.98*beat)
        if arpeggio:
            pluck(t+beat/3,59,.24,.8*beat);pluck(t+2*beat/3,55,.23,.8*beat)
            if i%3==0:pluck(t,40,.34,1.25)
    sf.write(path,audio*.78/max(abs(audio)),rate)
    return times


class PhraseTests(unittest.TestCase):
    def setUp(self):
        folder=tempfile.TemporaryDirectory();self.addCleanup(folder.cleanup)
        self.path=Path(folder.name)/"phrase.wav"

    def test_four_substitutions_including_neighbors_and_an_omission(self):
        changes={4:68,5:68,10:66,17:73}
        times=render(self.path,MELODY,np.linspace(.70,.54,len(MELODY)),changes=changes,omitted={8})
        result=evidence(self.path,"listen-classical-romance")[0]
        spots={(s["measure"]-1)*3+s["beat"]-1:s for s in result["spots"]}
        self.assertEqual(set(spots),set(changes))
        for i in changes:self.assertAlmostEqual(spots[i]["time"],times[i],delta=.12)
        self.assertIn(8,[(s["measure"]-1)*3+s["beat"]-1 for s in result["unclear_notes"]])
        self.assertFalse(result.get("buzz"))
        score=result["playing_score"]
        self.assertEqual(score["pitches"]-score["matched"],4)
        self.assertEqual(score["unclear"],1)
        self.assertEqual(score["value"],round(50*(score["matched"]/score["pitches"]+score["steady"]/score["beats"])))

    def test_score_changes_with_either_pitch_or_pulse(self):
        from listening_coach import playing_score
        facts={"score_match":{"matched_notes":18},"spots":[{},{}],"unclear_notes":[{}]}
        intervals=[{"seconds":.6}]*10
        self.assertEqual(playing_score(facts,intervals)["value"],95)
        intervals[5:]=[{"seconds":.4}]*5
        self.assertEqual(playing_score(facts,intervals)["value"],70)
        self.assertIsNone(playing_score(facts,intervals[:3]))
        self.assertIsNone(playing_score({},intervals))

    def test_whole_take_reaches_second_phrase_with_absolute_replay_times(self):
        changes={4:68,5:68,10:66,17:73}
        times=render(self.path,MELODY,np.linspace(.70,.54,len(MELODY)),changes=changes,omitted={8})
        phrase,rate=sf.read(self.path)
        repeat=len(phrase)/rate+15
        sf.write(self.path,np.r_[phrase,np.zeros(15*rate),phrase],rate)
        result=full_evidence(self.path,"listen-classical-romance")
        self.assertEqual(result["scope"],"full")
        for field,expected in [("spots",list(changes)),("unclear_notes",[8])]:
            markers=result[field]
            self.assertEqual(len(markers),2*len(expected))
            for marker,t in zip(markers,[times[i]+offset for offset in (0,repeat) for i in expected]):
                self.assertAlmostEqual(marker["time"],t,delta=.13)
        assessment,priorities=performance_overview(result)
        self.assertIn("8 melody notes differ",assessment)
        self.assertIn("unclear on 2 beats",assessment)
        self.assertIn("notes_and_pulse",priorities)
        self.assertEqual(result["playing_score"]["pitches"]-result["playing_score"]["matched"],8)
        self.assertEqual(result["playing_score"]["unclear"],2)
        self.assertTrue(any(m["time"]>30 for m in result["matched_bars"]))

    def test_rattle_candidate_on_a_changed_note_is_withheld(self):
        from listening_coach import articulation
        times=render(self.path,MELODY,[.63]*len(MELODY),changes={10:66})
        def candidate(signal):
            facts=articulation(signal)
            marker={"time":times[10]}
            return {**facts,"buzz":marker,"buzz_spots":[marker]}
        with patch("listening_coach.articulation",candidate):
            result=evidence(self.path,"listen-classical-romance")[0]
        self.assertEqual([(s["measure"],s["beat"]) for s in result["spots"]],[(4,2)])
        self.assertFalse(result.get("buzz"))
        self.assertFalse(result.get("buzz_spots"))

    def test_mid_piece_with_no_regular_arpeggio_and_long_lead_in(self):
        notes=MELODY[7:];times=render(self.path,notes,[.68]*len(notes),start=8.4,arpeggio=False,changes={7:75})
        result=evidence(self.path,"listen-classical-romance")[0]
        self.assertTrue(result.get("reference_recognized"))
        self.assertEqual([(s["measure"],s["beat"]) for s in result["spots"]],[(5,3)])
        self.assertAlmostEqual(result["spots"][0]["time"],times[7],delta=.11)

    def test_an_unrelated_scale_does_not_get_note_accusations(self):
        notes=[60,62,64,65,67,69,71,72,74,76,74,72,71,69,67,65,64,62,60]
        render(self.path,notes,[.52]*len(notes))
        result=evidence(self.path,"listen-classical-romance")[0]
        self.assertFalse(result.get("reference_recognized"))
        self.assertEqual(result["spots"],[])
        self.assertIsNone(result.get("playing_score"))
        self.assertGreaterEqual(len(result["pluck_groups"]),2)

if __name__=="__main__":unittest.main()
