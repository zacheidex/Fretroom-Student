"""Controlled listening checks. Runs with the private studio environment, without network access."""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import numpy as np
from scipy.signal import butter, sosfilt
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"Tools"))
from listening_coach import evidence, listen, articulation, coaching_choices


class ListeningTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.wav = Path(self.tmp.name)/"take.wav"

    def test_level_matched_eq_and_duplicate(self):
        x, rate = sf.read(ROOT/"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav")
        phrase = x[rate:rate*5]*.3
        darker = sosfilt(butter(3,1000,fs=rate,output="sos"),phrase)
        darker *= np.linalg.norm(phrase)/np.linalg.norm(darker)
        for first, second, label in [(darker,phrase,"brighter"),(phrase,darker,"darker"),(phrase,phrase,"similar")]:
            sf.write(self.wav,np.r_[first,second],rate)
            facts, clip = evidence(self.wav,"listen-classical")
            self.assertEqual(facts["direction"],label)
            self.assertTrue(clip.startswith(b"RIFF"))

    def test_attack_and_tail_on_known_envelopes(self):
        r = 24000
        t = np.arange(int(.45*r))/r
        env = np.minimum(1,t/.006)*np.exp(-t/.2)
        for change in ("edge", "even"):
            decay = np.exp(-t/.055) if change=="edge" else 1
            note = .25*env*(np.sin(2*np.pi*300*t)+.7*decay*np.sin(2*np.pi*2400*t))
            result = articulation(np.tile(np.r_[note,np.zeros(1200)],9)).get("attack",{})
            if change=="edge":
                self.assertGreater(result["delta_db"],4)
                self.assertIn("fade",result["description"])
            else:
                self.assertNotIn("description",result)

    def test_bad_inputs_never_request_model(self):
        rng = np.random.default_rng(431)
        t=np.arange(96000)/24000
        for y in (np.zeros_like(t),rng.normal(0,.1,len(t)),np.sin(2*np.pi*220*t)*.5,np.clip(1.8*np.sin(2*np.pi*200*t),-1,1)):
            sf.write(self.wav,y,24000)
            with patch("listening_coach.urlopen",side_effect=AssertionError("unexpected API call")):
                result=listen(self.wav,"listen-metal","unused")
            self.assertEqual(result["status"],"insufficient")
            self.assertNotIn("model",result)

    def test_pitch_exercise_requires_a_flagged_note(self):
        facts={"direction":"similar","spots":[]}
        self.assertNotIn("pitch_transition",coaching_choices(facts,"classical"))
        facts["spots"]=[{"time":3.9,"expected":"G4","detected":"G♯4"}]
        self.assertEqual(coaching_choices(facts,"classical"),["pitch_transition"])


if __name__ == "__main__":
    unittest.main()
