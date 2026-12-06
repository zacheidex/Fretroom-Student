"""Audio-grounded checks; no API key or OpenAI request is needed.

Prepare fixtures with Tools/prepare-classical-demo.py, then run with the
classical environment's Python. These tests check known musical interventions,
not agreement between two copies of the detector.
"""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch
from urllib.error import URLError

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "Tools"))
from classical_analysis import analyze_file
import classical_coach


class ClassicalAudioTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.directory = tempfile.TemporaryDirectory(prefix="fretroom-validation-")
        cls.results = {}
        cls.real, cls.rate = sf.read(ROOT / "GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav")

    @classmethod
    def tearDownClass(cls):
        output = ROOT / "Build/Validation/classical-test-results.json"
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(cls.results, indent=2) + "\n")
        cls.directory.cleanup()

    def analyze(self, name, samples=None):
        path = ROOT / "Build/Validation" / (name + ".wav")
        if samples is not None:
            path = Path(self.directory.name) / (name + ".wav")
            sf.write(path, samples, self.rate)
        result = analyze_file(path)
        self.results[name] = result
        return result

    def test_steady_arpeggio(self):
        result = self.analyze("romance-steady")
        self.assertEqual(result["melody"]["status"], "recognized")
        self.assertEqual(result["melody"]["transposition_semitones"], 0)
        self.assertAlmostEqual(result["timing"]["estimated_bpm"], 84, delta=2)
        self.assertEqual(result["moments"], [])

    def test_known_changed_note(self):
        result = self.analyze("romance-wrong-note")
        spots = result["melody"]["check_spots"]
        self.assertEqual(len(spots), 1)
        self.assertEqual((spots[0]["measure"],spots[0]["beat"]),(2,3))
        self.assertEqual((spots[0]["expected"], spots[0]["detected"]), ("G4", "G♯4"))
        self.assertAlmostEqual(spots[0]["time"], .3 + 5 * 60 / 84, delta=.15)

    def test_transposition_is_not_a_mistake(self):
        result = self.analyze("romance-transposed")
        self.assertEqual(result["melody"]["transposition_semitones"], 2)
        self.assertEqual(result["melody"]["check_spots"], [])

    def test_known_inserted_pause(self):
        result = self.analyze("romance-pause")
        self.assertTrue(any(4.2 < m["time"] < 4.6 and m.get("gap_ms", 0) > 700 for m in result["moments"]))

    def test_real_performance(self):
        result = self.analyze("real-performance", self.real)
        self.assertEqual(result["melody"]["transposition_semitones"], 2)
        self.assertEqual(result["melody"]["check_spots"], [])

    def test_phone_like_variants(self):
        rng = np.random.default_rng(42)
        rms = np.sqrt(np.mean(self.real ** 2))
        variants = {
            "quiet-phone": self.real * .12,
            "phone-noise": self.real + rng.normal(0, rms / 10, len(self.real)),
            "opposite-stereo": np.column_stack([self.real, -self.real]),
            "delayed-start": np.concatenate([np.zeros(4 * self.rate), self.real]),
        }
        for name, samples in variants.items():
            with self.subTest(name=name):
                result = self.analyze(name, samples)
                self.assertEqual(result["melody"]["status"], "recognized")
                self.assertEqual(result["melody"]["check_spots"], [])

    def test_non_performances_do_not_get_confident_feedback(self):
        n = self.rate * 8
        variants = {"silence": np.zeros(n), "noise-only": np.random.default_rng(11).normal(0, .03, n),
                    "held-tone": .1 * np.sin(2 * np.pi * 440 * np.arange(n) / self.rate)}
        for name, samples in variants.items():
            with self.subTest(name=name):
                result = self.analyze(name, samples)
                self.assertEqual(result["melody"]["status"], "uncertain")
                self.assertIsNone((result["timing"] or {}).get("estimated_bpm"))
                self.assertIsNone((result["timing"] or {}).get("typical_gap_ms"))
                self.assertEqual(result["moments"], [])
                with patch.object(classical_coach, "urlopen", side_effect=AssertionError("No AI call for uncertain audio")):
                    self.assertEqual(classical_coach.practice_feedback(result, "test-key")["source"], "local")

    def test_duration_limit(self):
        path = Path(self.directory.name) / "too-long.wav"
        sf.write(path, np.zeros(self.rate * 61), self.rate)
        with self.assertRaisesRegex(ValueError, "between 2 and 60"):
            analyze_file(path)

    def test_optional_second_performer_is_honest(self):
        path = ROOT / "Build/Validation/greeninger-opening.wav"
        if not path.exists():
            self.skipTest("Independent CC0 recording has not been downloaded")
        result = self.analyze("greeninger-opening")
        self.assertEqual(result["melody"]["status"], "uncertain")
        self.assertIsNone(result["timing"]["estimated_bpm"])
        self.assertIsNone(result["timing"]["typical_gap_ms"])
        self.assertEqual(result["moments"], [])

    def test_api_failure_preserves_measured_feedback(self):
        facts = {"status": "analyzed", "duration": 20, "recording": {}, "timing": {"estimated_bpm": 84},
                 "melody": {"status": "recognized"}, "moments": [], "summary": "Opening recognized."}
        with patch.object(classical_coach, "ROOT", Path(self.directory.name)), \
                patch.object(classical_coach, "urlopen", side_effect=URLError("offline")):
            result = classical_coach.practice_feedback(facts, "test-key")
        self.assertEqual(result["source"], "local")
        self.assertEqual(len(result["practice"]), 3)
        self.assertIn("unavailable", result["availability"])
        usage = json.loads((Path(self.directory.name) / "Build/openai-demo-usage.json").read_text())
        self.assertEqual(usage["requests"], 1, "Failed attempts must count toward the request cap")

    def test_api_request_limit(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / "Build").mkdir()
            (root / "Build/openai-demo-usage.json").write_text(json.dumps({"requests": 100, "estimated_usd": .1}))
            facts = {"status": "analyzed", "timing": {"estimated_bpm": 84}, "melody": {"status": "recognized"}}
            with patch.object(classical_coach, "ROOT", root), \
                    patch.object(classical_coach, "urlopen", side_effect=AssertionError("Request cap exceeded")):
                result = classical_coach.practice_feedback(facts, "test-key")
            self.assertEqual(result["source"], "local")
            self.assertIn("limit", result["availability"])


if __name__ == "__main__":
    unittest.main(verbosity=2)
