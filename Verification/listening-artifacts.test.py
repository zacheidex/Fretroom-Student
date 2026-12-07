"""Pair real recorded guitar plucks with known timing and controlled recording artifacts."""
from pathlib import Path
import sys
import tempfile
import unittest

import numpy as np
from scipy.signal import butter, sosfilt
import soundfile as sf

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/"Tools"))
from listening_coach import evidence, tempo_change


def take(gaps, *, pre=False, buzz=False, scratch=False):
    audio, rate = sf.read(ROOT/"GuitarTeacherTwin/AudioResources/SteelStrings.wav")
    onsets = 1.8 + np.r_[0,np.cumsum(gaps)]
    signal = np.zeros(round((onsets[-1]+.45)*rate))
    random = np.random.default_rng(287)
    if pre:
        for start, duration in [(.22,.09),(.65,.31),(1.45,.12)]:
            noise = random.normal(0,.14,round(duration*rate))*np.hanning(round(duration*rate))
            signal[round(start*rate):round(start*rate)+len(noise)] += noise
    for i,t in enumerate(onsets):
        string = (3,4,5,4)[i%4]
        pos = round(t*rate)
        sample = audio[2*rate*string:2*rate*string+round(.42*rate)].copy()
        sample *= .40
        sample[-round(.04*rate):] *= np.linspace(1,0,round(.04*rate))
        if (buzz or scratch) and i==9:
            u = np.arange(len(sample))/rate
            if buzz:
                # A decaying train of short contact impulses synchronized to a vibrating B string.
                period = (u*246.94)%1
                impulses = np.exp(-period/.029)
                rattle = sosfilt(butter(2,[2200,7600],btype="bandpass",fs=rate,output="sos"),impulses)
                sample += .42*rattle*np.minimum(1,u/.02)*np.exp(-u/.15)
            if scratch:
                noise = sosfilt(butter(3,1900,btype="highpass",fs=rate,output="sos"),random.normal(size=len(u)))
                sample += .13*noise*(u<.05)*np.exp(-u/.028)
        signal[pos:pos+len(sample)] += sample
    return signal,rate,onsets


class ArtifactTests(unittest.TestCase):
    def analyze(self, gaps, **kwargs):
        y,r,times = take(gaps,**kwargs)
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder)/"take.wav"
            sf.write(path,y,r)
            return evidence(path,"listen-classical")[0],times

    def test_room_noise_is_not_a_guitar_fault(self):
        for pre in (False,True):
            facts,_=self.analyze([.36]*24,pre=pre)
            self.assertEqual(facts["status"],"reviewed")
            for flag in ("scratch","buzz","tempo_change"):
                self.assertNotIn(flag,facts)

    def test_rattle_while_playing_and_rushing_together(self):
        facts,t=self.analyze(np.linspace(.42,.29,24),pre=True,buzz=True)
        self.assertAlmostEqual(facts["buzz"]["time"],t[9],delta=.10)
        self.assertNotIn("scratch",facts)
        change=facts["tempo_change"]
        self.assertGreater(change["change_percent"],20)
        self.assertGreater(change["time"],t[3])

    def test_noisy_attack_is_distinct_from_ringing_buzz(self):
        facts,t=self.analyze([.36]*24,pre=True,scratch=True)
        self.assertAlmostEqual(facts["scratch"]["time"],t[9],delta=.10)
        self.assertNotIn("buzz",facts)

    def test_ringing_rattle_can_be_heard_when_score_is_unrelated(self):
        signal,rate,onsets=take([.36]*24,buzz=True)
        with tempfile.TemporaryDirectory() as folder:
            path=Path(folder)/"rattle.wav"
            sf.write(path,signal,rate)
            facts,_=evidence(path,"listen-classical-romance")
        self.assertFalse(facts.get("reference_recognized"))
        self.assertAlmostEqual(facts["buzz"]["time"],onsets[9],delta=.10)

    def test_recorded_performance_controls(self):
        files = [ROOT/"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"]
        other = ROOT/"Build/Validation/greeninger-opening.wav"
        if other.exists():
            files.append(other)
        for path in files:
            facts,_ = evidence(path,"listen-classical")
            for key in ("scratch","buzz","tempo_change"):
                self.assertNotIn(key,facts,path.name)

    def test_score_timing_recovers_an_acceleration_and_keeps_original_timestamps(self):
        from classical_analysis import ROMANCE, match_opening
        gaps = np.r_[[.69]*18,np.linspace(.69,.46,6),[.46]*20]
        times = 2.85 + np.r_[0,np.cumsum(gaps)]
        events = [{"time":float(t),"end":float(t)+.3,"midi":int(n),"strength":.78} for t,n in zip(times,ROMANCE)]
        pairs = match_opening(events,None,times[-1]+1)["pulse_notes"]
        change = tempo_change([p["time"] for p in pairs],[p["beat"] for p in pairs])
        self.assertAlmostEqual(change["early_bpm"],87,delta=2)
        self.assertAlmostEqual(change["late_bpm"],130,delta=2)
        self.assertGreater(change["time"],times[17])
        self.assertLess(change["time"],times[27])

    def test_a_pause_or_new_subdivision_is_not_rushing(self):
        for gaps in ([.36]*10+[.78]+[.36]*12,[.4]*12+[.2]*12,[.36]*12+[.24]*12):
            self.assertIsNone(tempo_change(np.r_[0,np.cumsum(gaps)]))

if __name__=="__main__":
    unittest.main()
