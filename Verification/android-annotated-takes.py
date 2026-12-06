"""Evaluate saved WAVs in the isolated emulator against matching IDMT onset CSVs."""
import argparse
import csv
import io
import json
from pathlib import Path
import subprocess
import time
import wave

from android_cdp import Chrome

parser = argparse.ArgumentParser()
parser.add_argument("directory", type=Path, help="Mono PCM16 WAVs and time-in-seconds CSVs with matching stems")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
adb = [str(root/"Build/AndroidSDK/platform-tools/adb"), "-P", "5038", "-s", "emulator-5580"]
package = "com.fretroom.practice.debug"
pid = subprocess.check_output(adb+["shell","pidof",package],text=True).strip()
subprocess.run(adb+["forward","tcp:9224","localabstract:webview_devtools_remote_"+pid],check=True,stdout=subprocess.DEVNULL)
c = Chrome()
c.js('document.querySelector("[data-tab=record]").click(); window.benchmarkHits = {};'
     'const realHandler = Fretroom.event; Fretroom.event = e => {'
     'if(e.type==="studioMeasurement") benchmarkHits[e.id]=GuitarStudio.pluckTimes(e.take); realHandler(e);};')
total_hits=total_labels=total_matches=0
for file in sorted(args.directory.glob("*.wav")):
    with wave.open(str(file)) as src:
        assert src.getnchannels()==1 and src.getsampwidth()==2
        rate=src.getframerate()
        pcm=src.readframes(rate*30)
    # RecordingStore uses Android's canonical 44-byte PCM WAV header.
    wav=io.BytesIO()
    with wave.open(wav,"wb") as dst:
        dst.setparams((1,2,rate,0,"NONE",""));dst.writeframes(pcm)
    take=f"take-{time.time_ns()//1000000}-abccd123.wav"
    subprocess.run(adb+["shell","-T","run-as",package,"sh","-c",f"'cat > files/recordings/{take}'"],input=wav.getvalue(),check=True)
    c.js("FretroomNative.takes()")
    key=json.dumps(take)
    c.until(f'[...document.querySelector("#takes").options].some(o=>o.value==={key})',10)
    c.js(f'document.querySelector("#takes").value={key};document.querySelector("#takes").dispatchEvent(new Event("change"))')
    c.until(f'Array.isArray(benchmarkHits[{key}]) && !document.getElementById("feedback").hidden',12)
    hits=c.js(f'benchmarkHits[{key}]')
    with file.with_suffix(".csv").open() as annotations:
        labels=[float(row[0]) for row in csv.reader(annotations)]
    labels=[t for t in labels if 0<=t<len(pcm)/(2*rate)]
    remaining=set(hits)
    for t in labels:
        if not remaining:break
        spot=min(remaining,key=lambda h:abs(h-t))
        if abs(t-spot)<=.05:remaining.remove(spot)
    matched=len(hits)-len(remaining)
    print(file.stem,matched,len(hits),len(labels),flush=True)
    total_matches+=matched;total_hits+=len(hits);total_labels+=len(labels)
assert total_labels and total_hits
print(f"{total_matches} matches / {total_hits} detections / {total_labels} labels; precision {total_matches/total_hits:.1%}, recall {total_matches/total_labels:.1%}")
