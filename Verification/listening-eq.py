"""Measure labelled, level-matched tone changes in annotated real guitar recordings."""
import argparse
import csv
from pathlib import Path
import sys
from tempfile import TemporaryDirectory

import numpy as np
import soundfile as sf
from scipy.signal import butter, sosfiltfilt

sys.path.insert(0, str(Path(__file__).resolve().parents[1]/"Tools"))
from listening_coach import evidence

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("directory", type=Path, help="Matching IDMT guitar WAVs and onset CSVs")
args = parser.parse_args()
with TemporaryDirectory() as tmp:
    target = Path(tmp)/"opening.wav"
    for file in sorted(args.directory.glob("*.wav")):
        with file.with_suffix(".csv").open() as marks:
            onset = float(next(csv.reader(marks))[0])
        channels, rate = sf.read(file, always_2d=True)
        channel = np.argmax(np.mean(channels**2, axis=0))
        start = round(onset*rate)
        phrase = channels[start:start+4*rate, channel]
        phrase = phrase*.22/max(1e-12, np.max(np.abs(phrase)))
        high = sosfiltfilt(butter(3, 1400, fs=rate, btype="highpass", output="sos"), phrase)
        for expected, gain in [("brighter",9),("similar",0),("darker",-9)]:
            changed = phrase+(10**(gain/20)-1)*high
            changed *= np.linalg.norm(phrase)/np.linalg.norm(changed)
            sf.write(target,np.r_[phrase,changed],rate)
            mode = "listen-metal" if "metal" in file.stem else "listen-classical"
            result, _ = evidence(target, mode)
            print(file.stem, expected, result.get("direction", result["status"]), result.get("brightness_delta_db"))
