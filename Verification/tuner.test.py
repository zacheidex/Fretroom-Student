"""Known pitches, offsets, real guitar strings and non-pitched input through the shipped YIN code."""
from pathlib import Path
import json,subprocess,statistics
import numpy as np
import soundfile as sf
ROOT=Path(__file__).resolve().parents[1];JAVA=ROOT/'Build/Java17/bin';OUT=ROOT/'Build/TunerValidation';OUT.mkdir(exist_ok=True)
subprocess.run([str(JAVA/'javac'),'-d',str(OUT),str(ROOT/'Android/app/src/main/java/com/fretroom/practice/PitchAnalyzer.java'),str(ROOT/'Verification/PitchProbe.java')],check=True)
results=[]
def check(name,y,sr,target=None,tolerance=3,minimum_fraction=.8):
 path=OUT/(name+'.wav');sf.write(path,y,sr,subtype='PCM_16')
 r=json.loads(subprocess.check_output([str(JAVA/'java'),'-cp',str(OUT),'PitchProbe',str(path)]))
 if target is None:assert not r['pitches'],(name,'false pitch',r)
 else:
  assert len(r['pitches'])/r['frames']>=minimum_fraction,(name,'not tracked',r)
  cents=1200*np.log2(np.array(r['pitches'])/target)
  assert np.percentile(abs(cents),90)<tolerance,(name,'wrong pitch',np.percentile(abs(cents),90))
  r['median_cents_error']=float(np.median(cents));r['p90_cents_error']=float(np.percentile(abs(cents),90))
 r.update(name=name);results.append(r)
 print('PASS',name,'pitched frames',len(r['pitches']),flush=True)
freqs=[82.40689,110,146.83238,195.99772,246.94165,329.62756]
for sr in [16000,44100,48000]:
 t=np.arange(sr*2)/sr
 for index,f in enumerate(freqs):
  for offset in [-25,0,25]:
   hz=f*2**(offset/1200);y=.09*np.sin(2*np.pi*hz*t)+.16*np.sin(4*np.pi*hz*t)+.06*np.sin(6*np.pi*hz*t)
   y*=np.exp(-t*.6);y+=np.random.default_rng(10).normal(0,.001,len(t))
   check(f'{sr}-string{6-index}-{offset:+}',y,sr,hz)
pack,sr=sf.read(ROOT/'GuitarTeacherTwin/AudioResources/SteelStrings.wav')
for i,f in enumerate(freqs):check('recorded-string'+str(6-i),pack[i*sr*2+int(sr*.2):(i+1)*sr*2],sr,f,35,.6)
for name,y in [('silence',np.zeros(48000*3)),('noise',np.random.default_rng(23).normal(0,.08,48000*3))]:check(name,y,48000)
(OUT/'results.json').write_text(json.dumps({'cases':len(results),'physical_phone_tested':False,'results':results},indent=2)+'\n')
