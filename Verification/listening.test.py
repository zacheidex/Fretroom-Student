"""Controlled listening checks. Runs with the private studio environment, without network access."""
import sys
import json
import base64
import os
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

    def test_model_reviews_capture_quality_without_inventing_performance_feedback(self):
        rng = np.random.default_rng(431)
        t=np.arange(96000)/24000
        for label,y in zip(("quiet","noise","sparse","clipped"), (np.zeros_like(t),rng.normal(0,.1,len(t)),np.sin(2*np.pi*220*t)*.5,np.clip(1.8*np.sin(2*np.pi*200*t),-1,1))):
            sf.write(self.wav,y,24000)
            reply=json.dumps({"focus":label,"tone_focus":"uncertain","repetitions":3,"instruction":"Record the phrase again closer to the phone."})
            with patch("listening_coach.update_allowance"), patch("listening_coach.request_coach",return_value=reply) as request:
                result=listen(self.wav,"listen-classical","unused")
            self.assertEqual(result["status"],"insufficient")
            self.assertEqual(result["model"],"gpt-realtime-2.1")
            request.assert_called_once()

    def test_local_teacher_and_cloud_recovery(self):
        from listening_coach import StudioUnavailable
        sf.write(self.wav,np.zeros(96000),24000)
        prediction=json.dumps(dict(focus="quiet",tone_focus="uncertain",repetitions=3,
                                   instruction="Move closer to the phone and repeat the phrase."))
        with patch.dict(os.environ, {"FRETROOM_LOCAL_COACH":"qwen3:14b"}), patch("listening_coach.update_allowance") as charge, patch("listening_coach.request_coach",return_value=prediction) as cloud:
            with patch("listening_coach.request_local",return_value=prediction):
                result=listen(self.wav,"listen-classical",None)
                self.assertEqual((result["model"],result["model_input"]),("qwen3:14b","measured-audio"))
                charge.assert_not_called()
                cloud.assert_not_called()
            for failure in ("{}", StudioUnavailable("unavailable")):
                with patch("listening_coach.request_local",return_value=failure,side_effect=failure if isinstance(failure,Exception) else None):
                    result=listen(self.wav,"listen-classical","unused")
                    self.assertEqual((result["model"],result["model_input"]),("gpt-realtime-2.1","audio"))
                    with self.assertRaises(StudioUnavailable):
                        listen(self.wav,"listen-classical",None)
            self.assertEqual(cloud.call_count,2)
            self.assertEqual(charge.call_count,2)

    def test_full_audio_stays_local_even_on_model_failure(self):
        from listening_coach import StudioUnavailable
        sf.write(self.wav,np.zeros(96000),24000)
        with patch("listening_coach.request_coach") as cloud, patch("listening_coach.update_allowance") as charge:
            for local in ("","unavailable"):
                with patch.dict(os.environ,{"FRETROOM_LOCAL_COACH":local}), patch("listening_coach.request_local",side_effect=StudioUnavailable("offline")):
                    with self.assertRaises(StudioUnavailable):
                        listen(self.wav,"listen-classical-full","unused")
            cloud.assert_not_called()
            charge.assert_not_called()

    def test_local_tone_prioritizes_a_marked_scratch_then_a_clear_change(self):
        from listening_coach import local_exercise
        facts = dict(spots=[], direction="brighter", tone="The edge softens.", attack={"time":2.6})
        responses = [json.dumps(dict(focus=focus, repetitions=3, instruction="Compare two passes of the phrase."))
                     for focus in ("match_colour","even_edge")]
        with patch("listening_coach.request_local",side_effect=responses):
            review=json.loads(local_exercise("local", facts, "classical", ["match_colour"]))
            self.assertEqual(review["tone_focus"],"brightness")
            facts["scratch"]={"time":3.1}
            review=json.loads(local_exercise("local", facts, "classical", ["even_edge"]))
            self.assertEqual(review["tone_focus"],"scratch")

    def test_lesson_fields_and_cloud_fallback(self):
        from listening_coach import read_lesson, assignment_choices
        def encoded(brief):
            return base64.b64encode(json.dumps({"version":1,**brief}).encode()).decode()
        lesson=read_lesson(encoded({"goal":"barre","bpm":56,"cue":"My private lesson cue"}),"classical")
        self.assertEqual(lesson["bpm"],56)
        with self.assertRaises(ValueError):
            read_lesson(encoded({"goal":"pima"}),"metal")
        with self.assertRaises(ValueError):
            read_lesson(encoded({"cue":"x"*321}),"classical")
        self.assertEqual(assignment_choices("classical",{"quality":"quiet"},lesson),[])
        result={"spots":[],"reference_recognized":True,"direction":"similar","tone":"Even","status":"reviewed"}
        raw=json.dumps(dict(focus="repeat_control",tone_focus="brightness",repetitions=3,instruction="Play the phrase again softly."))
        with patch("listening_coach.evidence",return_value=(result,b"wav")),patch("listening_coach.update_allowance"),patch.dict(os.environ,{"FRETROOM_LOCAL_COACH":""}),patch("listening_coach.request_coach",return_value=raw) as cloud:
            review=listen(self.wav,"listen-classical","unused",lesson)
        self.assertEqual(review["practice_plan"]["id"],"barre")
        self.assertNotIn(lesson["cue"],str(cloud.call_args))
        self.assertNotIn(lesson["cue"],str(review))

    def test_scratch_marker_is_localized_and_absent_on_clean_control(self):
        rate = 24000
        t = np.arange(int(.30*rate))/rate
        envelope = np.minimum(1,t/.008)*np.exp(-9*t)
        note = envelope*(.25*np.sin(2*np.pi*330*t)+.07*np.sin(2*np.pi*660*t))
        clean = np.tile(np.r_[note,np.zeros(int(.10*rate))],12)
        sf.write(self.wav,clean,rate)
        facts,_ = evidence(self.wav,"listen-classical")
        self.assertNotIn("scratch",facts)
        offset = int(2.8*rate)
        u = np.arange(int(.09*rate))/rate
        burst = sosfilt(butter(3,1900,btype="highpass",fs=rate,output="sos"),np.random.default_rng(201).normal(size=len(u)))
        clean[offset:offset+len(u)] += .16*burst*np.exp(-22*u)
        sf.write(self.wav,clean,rate)
        facts,_ = evidence(self.wav,"listen-classical")
        self.assertAlmostEqual(facts["scratch"]["time"],2.8,delta=.08)

    def test_pitch_exercise_requires_a_flagged_note(self):
        facts={"direction":"similar","spots":[]}
        self.assertNotIn("pitch_transition",coaching_choices(facts,"classical"))
        facts["spots"]=[{"time":3.9,"expected":"G4","detected":"G♯4"}]
        self.assertEqual(coaching_choices(facts,"classical"),["pitch_transition"])


if __name__ == "__main__":
    unittest.main()
