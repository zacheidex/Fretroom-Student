"""Evaluate score alignment on controlled edits to a recorded human performance."""
from pathlib import Path
from tempfile import TemporaryDirectory
import sys

import librosa
import numpy as np
import soundfile as sf

root = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(root / "Tools"))
from listening_coach import evidence

performance = root / "GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"
audio, rate = sf.read(performance)
baseline, _ = evidence(performance, "listen-classical-romance")
assert baseline.get("reference_recognized") and not baseline["spots"]
print("Original performance: no wrong-note flags.")

# Each edit shifts all sounding material in one short region, including accompaniment.
# Expected pitches below are in the performer's key, two semitones above the reference.
edits = [
    (2.72, 3.23,  1, (2, 2, "C5", "B4")),
    (4.43, 4.97, -1, (3, 2, "G4", "G♯4")),
    (6.06, 6.60,  1, (4, 2, "A♯4", "A4")),
]
found = 0
with TemporaryDirectory() as folder:
    take = Path(folder) / "edited.wav"
    for start, stop, shift, expected in edits:
        first, last = round(start * rate), round(stop * rate)
        region = audio[first:last]
        shifted = librosa.effects.pitch_shift(region, sr=rate, n_steps=shift, n_fft=1024)
        fade = np.ones(len(region))
        length = int(.015 * rate)
        fade[:length] = np.linspace(0, 1, length)
        fade[-length:] = np.linspace(1, 0, length)
        modified = audio.copy()
        modified[first:last] += fade * (shifted - region)
        sf.write(take, modified, rate)
        facts, _ = evidence(take, "listen-classical-romance")
        spots = [(s["measure"], s["beat"], s["detected"], s["expected"]) for s in facts["spots"]]
        matched = expected in spots
        found += int(matched)
        print(f"{start:.2f}s, {shift:+d} semitone: expected {expected}, observed {spots}")
print(f"{found} of {len(edits)} edited passages localized with both pitches correct.")
