"""Render the two-bar, 100 BPM metal picking study used by the sample player."""
from array import array
import math
from pathlib import Path
import random
import wave

rate = 22050
step = 60 / 100 / 4
pcm = array("h", [0]) * (rate * 6)
# Repeated sixteenths, a written rest, then a short ascending turnaround.
notes = [40, 40, 40, 40, 43, 40, 40, 40, 40, 40, 40, 40, 46, 45, 43, 42] * 2
randomizer = random.Random(25)
for index, note in enumerate(notes):
    if index in (10, 11, 26, 27):
        continue
    period = round(rate / (440 * 2 ** ((note - 69) / 12)))
    string = [randomizer.uniform(-1, 1) for _ in range(period)]
    offset = round((0.3 + index * step) * rate)
    for i in range(round(.132 * rate)):
        pos = i % period
        value = string[pos]
        string[pos] = .49 * (value + string[(pos + 1) % period])
        envelope = min(1, i / 45, (round(.132 * rate) - i) / 190) * math.exp(-i / (rate * .103))
        pcm[offset+i] = round(16500 * math.tanh(3.6 * value) * envelope)
out = Path(__file__).resolve().parents[1] / 'GuitarTeacherTwin/AudioResources/MetalStudy.wav'
with wave.open(str(out), 'wb') as wav:
    wav.setparams((1, 2, rate, 0, 'NONE', 'not compressed'))
    wav.writeframes(pcm.tobytes())
