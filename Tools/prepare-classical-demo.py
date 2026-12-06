"""Prepare attributed real-performance demos and controlled audio checks."""
import hashlib
import json
from pathlib import Path
from urllib.request import Request, urlopen

import numpy as np
from scipy.signal import resample_poly
import soundfile as sf

ROOT=Path(__file__).resolve().parents[1]
VALIDATION=ROOT/"Build/Validation"
RESOURCES=ROOT/"GuitarTeacherTwin/AudioResources"
VALIDATION.mkdir(parents=True,exist_ok=True)
source=VALIDATION/"romanza-original.ogg"
url="https://upload.wikimedia.org/wikipedia/commons/8/89/Romanza_espa%C3%B1ola.ogg"
if not source.exists():
    with urlopen(Request(url,headers={"User-Agent":"FretroomDemoValidation/1.0"}),timeout=30) as response:
        data=response.read(8_000_001)
    if len(data)>8_000_000:
        raise ValueError("Unexpectedly large reference audio")
    source.write_bytes(data)
audio,sr=sf.read(source,always_2d=True)
start=.30
clip=audio[int(start*sr):int((start+24)*sr)].mean(axis=1)
clip=resample_poly(clip,22050,sr)
sf.write(RESOURCES/"SpanishRomanceDemo.wav",clip,22050,subtype="PCM_16")
at=8*22050
before,after=clip[:at].copy(),clip[at:].copy()
fade=220
before[-fade:]*=np.linspace(1,0,fade)
after[:fade]*=np.linspace(0,1,fade)
changed=np.concatenate([before,np.zeros(round(.60*22050)),after])
sf.write(RESOURCES/"SpanishRomancePauseDemo.wav",changed,22050,subtype="PCM_16")
metadata={"source_url":url,"source_page":"https://commons.wikimedia.org/wiki/File:Romanza_espa%C3%B1ola.ogg",
          "performer":"Alisa Gladyseva / Alias Guitar","license":"CC0 1.0",
          "source_sha256":hashlib.sha256(source.read_bytes()).hexdigest(),"excerpt_start_seconds":start,
          "excerpt_seconds":24,"pause_variant":{"inserted_at_seconds":8,"duration_seconds":.6}}
(RESOURCES/"SpanishRomanceDemo.json").write_text(json.dumps(metadata,indent=2)+"\n")

# These fixtures combine actual, overlapping guitar samples. All event times and
# pitch changes are known, unlike a human performance with expressive timing.
strings,rate=sf.read(RESOURCES/"SteelStrings.wav")
assert rate==22050 and len(strings)==rate*12
roots=np.array([40,45,50,55,59,64])
melody=[71,71,71,71,69,67,67,66,64,64,67,71]

def fixture(name,shift=0,wrong=False,pause=False):
    beat=60/84
    events=[]
    for i,pitch in enumerate(melody):
        t=.3+i*beat
        notes=[(t,pitch+(1 if wrong and i==5 else 0),.70,beat*1.05),
               (t+beat/3,59,.28,beat*.95),(t+2*beat/3,55,.26,beat*.95)]
        if i%3==0: notes.append((t,40,.36,1.8))
        for time,note,gain,duration in notes:
            if pause and time>=.3+6*beat: time+=.55
            events.append((time,note+shift,gain,duration))
    end=max(t+d for t,_,_,d in events)+.2
    wave=np.zeros(round(end*rate))
    for time,note,gain,duration in events:
        index=int(np.argmin(abs(roots-note)))
        sample=strings[index*rate*2:(index+1)*rate*2]
        ratio=2**((note-roots[index])/12)
        n=min(round(duration*rate),int((len(sample)-1)/ratio))
        tone=np.interp(np.arange(n)*ratio,np.arange(len(sample)),sample)*gain
        tone[-min(400,n):]*=np.linspace(1,0,min(400,n))
        first=round(time*rate)
        wave[first:first+n]+=tone
    wave*=.8/max(abs(wave))
    sf.write(VALIDATION/f"{name}.wav",wave,rate,subtype="PCM_16")
    return {"name":name,"tempo":84,"shift":shift,"wrong_note_index":5 if wrong else None,
            "pause_at":.3+6*beat if pause else None,"melody":melody,"events":events}

fixtures=[fixture("romance-steady"),fixture("romance-wrong-note",wrong=True),
          fixture("romance-transposed",shift=2),fixture("romance-pause",pause=True)]
(RESOURCES/"RomanceNoteStudy.wav").write_bytes((VALIDATION/"romance-wrong-note.wav").read_bytes())
(VALIDATION/"controlled-ground-truth.json").write_text(json.dumps(fixtures,indent=2)+"\n")
print("Prepared two real-performance demos and four controlled polyphonic fixtures.")
