"""Known-timing, overlapping guitar recordings for the Android streaming detector."""
from pathlib import Path
import json
import numpy as np
from scipy.signal import resample_poly
import soundfile as sf
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/"Build/PulseValidation";OUT.mkdir(parents=True,exist_ok=True)
pack,sr=sf.read(ROOT/"GuitarTeacherTwin/AudioResources/SteelStrings.wav")
samples=[pack[i*sr*2:(i+1)*sr*2] for i in range(6)]
cases=[]
def make(name,tempo=60,pattern=(0,3,4,5),subdivision=4,gain=1,noise=0,uneven=False,pause=False,rate=48000):
    times=[];t=1.3;gap=60/tempo/subdivision
    for i in range(64):
        times.append(t);t+=gap*([.72,1.28,.84,1.16][i%4] if uneven else 1)
        if pause and i==31:t+=.5
    y=np.zeros(int((t+.5)*sr));rng=np.random.default_rng(4)
    for i,time in enumerate(times):
        clip=samples[pattern[i%len(pattern)]].copy();clip[-500:]*=np.linspace(1,0,500)
        start=round(time*sr);n=min(len(clip),len(y)-start)
        y[start:start+n]+=clip[:n]*([.8,.55,.6,.62][i%4])
    y*=.7/max(abs(y));y*=gain
    y+=rng.normal(0,noise,len(y))
    if rate!=sr:y=resample_poly(y,rate,sr)
    sf.write(OUT/(name+".wav"),y,rate,subtype="PCM_16")
    cases.append(dict(name=name,tempo=tempo,subdivision=subdivision,times=times,uneven=uneven,pause=pause))
make("pima30",tempo=30);make("pima60");make("pima90",tempo=90);make("pima45",tempo=45);make("pami",pattern=(0,5,4,3))
make("six-note",pattern=(0,3,4,5,4,3),subdivision=3)
make("tremolo40",tempo=40,pattern=(0,5,5,5));make("six-note30",tempo=30,pattern=(0,3,4,5,4,3),subdivision=3)
make("tremolo80",tempo=80,pattern=(0,5,5,5));make("tremolo120",tempo=120,pattern=(0,5,5,5))
make("uneven",uneven=True);make("pause",pause=True);make("quiet",gain=.08);make("room-noise",noise=.003)
make("phone44100",rate=44100);make("sample22050",rate=22050)
for name,y in [("silence",np.zeros(48000*8)),("noise",np.random.default_rng(1).normal(0,.015,48000*8)),("held-tone",.1*np.sin(2*np.pi*330*np.arange(48000*8)/48000))]:
    sf.write(OUT/(name+".wav"),y,48000,subtype="PCM_16");cases.append(dict(name=name,tempo=60,subdivision=4,times=[]))
# Ambient sound can change after the initial calibration on a real phone.
rng=np.random.default_rng(71);t=np.arange(48000*10)/48000
for name,y in [
    ("rising-noise",rng.normal(0,1,len(t))*np.where(t<1,.0001,.02)),
    ("pulsed-noise",rng.normal(0,.035,len(t))*((np.sin(2*np.pi*4*t)>.7)&(t>1))),
    ("fan-and-hiss",(.03*np.sin(2*np.pi*120*t)+rng.normal(0,.015,len(t)))*np.minimum(1,np.maximum(0,t-1))),
]:
    sf.write(OUT/(name+".wav"),y,48000,subtype="PCM_16");cases.append(dict(name=name,tempo=60,subdivision=4,times=[]))
(OUT/"truth.json").write_text(json.dumps(cases,indent=2)+"\n")
print("Prepared",len(cases),"streaming audio cases")
