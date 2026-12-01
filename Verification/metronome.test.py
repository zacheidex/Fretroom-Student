"""Check acoustic click rejection and concurrent scored guitar strokes."""
import json
import subprocess
from pathlib import Path

root = Path(__file__).resolve().parents[1]
fixture_dir = root / "Build/PulseValidation"
truth = {c["name"]: c for c in json.loads((fixture_dir / "truth.json").read_text())}
java = root / "Build/Java17/bin"
out = root / "Build/AndroidApp/probe"
src = root / "Android/app/src/main/java/com/fretroom/practice"
out.mkdir(exist_ok=True, parents=True)
subprocess.run([java/"javac", "-d", out, src/"TremoloMetronome.java", src/"PulseAnalyzer.java",
                root/"Verification/MetronomeProbe.java"], check=True)
for name, rate, bpm, gain in [
    ("silence",16000,30,1), ("silence",44100,73,1), ("silence",48000,120,1),
    ("fan-and-hiss",48000,60,.6), ("pulsed-noise",48000,80,.6),
    ("tremolo40",16000,40,.7), ("tremolo80",44100,80,.7), ("tremolo120",48000,120,.7),
    ("quiet",48000,60,.4), ("room-noise",48000,60,.6), ("held-tone",44100,85,.8),
    ("rising-noise",48000,73,.8), ("noise",16000,30,.4), ("pause",48000,93,.5),
    ("uneven",44100,37,.7),
]:
    command = [java/"java","-cp",out,"com.fretroom.practice.MetronomeProbe",
               fixture_dir/(name+".wav"), str(bpm), str(rate), str(gain)]
    hits = json.loads(subprocess.check_output(command))
    expected = [t + (2 + 120 / bpm - 1.30) for t in truth[name]["times"]]
    unmatched = list(hits)
    matched = 0
    for t in expected:
        nearest = min(unmatched, key=lambda h: abs(h-t), default=None)
        if nearest is not None and abs(nearest-t) <= .08:
            unmatched.remove(nearest)
            matched += 1
    if expected:
        assert matched >= .95 * len(expected) and len(unmatched) <= .03 * len(hits), (name, matched, unmatched)
    else:
        assert not hits, (name, hits)
    print(f"{name} at {bpm} BPM, {rate} Hz: {matched}/{len(expected)} plucks, {len(unmatched)} extra", flush=True)
