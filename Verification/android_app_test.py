"""Integration checks in the isolated Android emulator. No physical microphone accuracy claim."""
from pathlib import Path
import io,json,subprocess,time,wave,sys
from http.client import RemoteDisconnected
from urllib.error import URLError
from android_cdp import Chrome
ROOT=Path(__file__).resolve().parents[1];OUT=ROOT/'Build/AndroidApp';ADB=[str(ROOT/'Build/AndroidSDK/platform-tools/adb'),'-P','5038','-s','emulator-5580'];PACKAGE='com.fretroom.practice.debug'
def adb(*args,**kwargs):return subprocess.check_output(ADB+list(args),**kwargs)
def connect():
 pid=adb('shell','pidof',PACKAGE).decode().strip();adb('forward','tcp:9224','localabstract:webview_devtools_remote_'+pid)
 for attempt in range(30):
  try:
   c=Chrome();c.until('typeof window.Fretroom?.event==="function" && document.getElementById("tune")!==null',15);return c
  except (RemoteDisconnected,URLError,StopIteration,ConnectionResetError):
   if attempt == 29: raise
   time.sleep(.3)
c=connect();results={}
def record_events():c.js('window.nativeEvents=[];const saved=Fretroom.event;Fretroom.event=e=>{nativeEvents.push(e);saved(e);};')
def click(id):c.js(f'document.getElementById({json.dumps(id)}).click()')
def tab(name):c.js(f'document.querySelector("[data-tab={name}]").click()')
def shot(name):
 time.sleep(.3);(OUT/name).write_bytes(adb('exec-out','screencap','-p'))
def value(id):return c.js(f'document.getElementById({json.dumps(id)}).textContent')
record_events();tab('practice');c.js('document.getElementById("pattern").value="pima";document.getElementById("pattern").dispatchEvent(new Event("change"));document.getElementById("tempo").value=60;document.getElementById("tempo").dispatchEvent(new Event("input"));scrollTo(0,0)')
assert c.js('document.documentElement.scrollWidth<=innerWidth');shot('app-home.png')
click('hear');c.until('!document.getElementById("exampleStatus").hidden',10);time.sleep(3)
assert c.js('nativeEvents.filter(e=>e.type==="frame").length===0'),'Example manufactured performance frames'
assert value('plucks')=='0';assert c.js('document.getElementById("live").hidden')
click('stopExample');c.until('!document.getElementById("start").disabled',10)
results['example_is_playback_only']=True
click('start');c.until('nativeEvents.some(e=>e.type==="frame"&&e.seconds>5)',15)
assert value('plucks')=='0';assert c.js('document.getElementById("hear").disabled');shot('app-live-silent.png');click('stop');c.until('!document.getElementById("start").disabled',10)
results['silent_microphone_zero_plucks']=True
assert c.js('document.getElementById("metronomeRow").hidden')
c.js('const pattern=document.getElementById("pattern");pattern.value="tremolo";pattern.dispatchEvent(new Event("change"))')
assert not c.js('document.getElementById("metronomeRow").hidden')
if not c.js('document.getElementById("metronome").checked'):click('metronome')
c.js('window.nativeEvents.length=0')
click('start');c.until('nativeEvents.some(e=>e.type==="started"&&e.metronome&&e.countIn===4)&&nativeEvents.some(e=>e.type==="frame"&&e.seconds>2.5)',12)
assert 'Count in' in value('guidance')
c.until('nativeEvents.some(e=>e.type==="frame"&&e.seconds>4.5)',8)
assert value('plucks')=='0' and 'metronome on' in value('mode')
assert c.js('document.getElementById("metronome").disabled')
tab('record');c.until('!document.getElementById("start").disabled',8);tab('practice')
assert c.js('document.getElementById("metronome").checked')
click('metronome')
c.js('window.nativeEvents.length=0');click('start')
c.until('nativeEvents.some(e=>e.type==="started"&&!e.metronome)',8)
click('stop');c.until('!document.getElementById("start").disabled',8)
results['optional_native_tremolo_metronome']=True
# Full native PCM capture and WAV finalization, then playback.
tab('record');before=c.js('document.getElementById("takes").options.length');click('record');c.until('document.getElementById("recordStatus").textContent==="Recording…"',10);time.sleep(3.2);click('record')
c.until(f'document.getElementById("takes").options.length>{before}&&!document.getElementById("record").disabled',15)
id=c.js('document.getElementById("takes").value');audio=adb('exec-out','run-as',PACKAGE,'cat','files/recordings/'+id)
with wave.open(io.BytesIO(audio)) as f:
 assert f.getnchannels()==1 and f.getsampwidth()==2;duration=f.getnframes()/f.getframerate();assert 2.5<duration<6
results['saved_wav_seconds']=duration
click('play');c.until('document.getElementById("play").textContent==="Ⅱ"',10);c.until('Number(document.getElementById("seek").value)>1',8);click('play');c.until('document.getElementById("play").textContent==="▷"',5)
click('speed');assert value('speed')=='¾×';click('play');c.until('document.getElementById("play").textContent==="Ⅱ"',8);click('play')
results['native_playback_and_slow_playback']=True
# A recording survives backgrounding and closes its microphone.
click('record');c.until('document.getElementById("recordStatus").textContent==="Recording…"',10);time.sleep(2)
adb('shell','input','keyevent','KEYCODE_HOME');c.until('document.getElementById("record").textContent.includes("Record")&&!document.getElementById("record").disabled',12)
assert c.js('document.getElementById("record").textContent.includes("Record")');results['background_saves_recording']=True
adb('shell','am','start','-n',PACKAGE+'/com.fretroom.practice.MainActivity');time.sleep(.6)
# Tuner microphone stays unpitched for silence. UI direction uses real detector outputs in tuner.test.py;
# here injected pitch events check presentation only, explicitly not microphone accuracy.
tab('tuner');click('tune');c.until('document.getElementById("tune").textContent==="Stop tuner"',8);time.sleep(2)
assert value('tunerNote')=='—';assert c.js('document.getElementById("needle").hidden');shot('app-tuner.png')
for hz,expected in [(110,'In tune'),(108.42,'flat'),(111.6,'sharp')]:
 c.js(f'for(let i=0;i<4;i++)Fretroom.event({{type:"pitch",hz:{hz},clarity:.99,rms:.1}})')
 assert expected in value('tunerStatus'),value('tunerStatus')
click('tune');c.until('document.getElementById("tune").textContent==="Start tuner"',8)
results['tuner_silence_and_display_direction']=True
# Validate share provider blocks ungranted callers.
unauthorized=subprocess.run(ADB+['shell','content','read','--uri','content://'+PACKAGE+'.takes/'+id],capture_output=True)
assert b'Permission Denial' in unauthorized.stderr+unauthorized.stdout or b'not exported' in unauthorized.stderr+unauthorized.stdout
results['recording_provider_requires_uri_grant']=True
# Force-stop/reopen: completed takes survive, no microphone restarts.
count=c.js('document.getElementById("takes").options.length');adb('shell','am','force-stop',PACKAGE);adb('shell','am','start','-n',PACKAGE+'/com.fretroom.practice.MainActivity');time.sleep(1);c=connect()
c.until(f'document.getElementById("takes").options.length==={count}',10)
assert not c.js('document.getElementById("start").disabled');results['takes_survive_restart']=True
# Reopen real recordings with real signal measurements on the offline device.
tab('record')
def select_take(take):
 c.js(f'document.getElementById("takes").value={json.dumps(take)};document.getElementById("takes").dispatchEvent(new Event("change"))')
 c.until('!document.getElementById("feedback").hidden',12)
select_take(id)
assert 'Too quiet' in value('finding') and 'Set the input' in value('exercisePlan')
results['automatic_quiet_review_after_restart']=True
def select_style(style):c.js(f'document.querySelector("[data-style={style}]").click()')
select_style('classical');click('tryExample');assert 'Measure 2, beat 3' in value('listeningDetails');c.js('takes.value="romance-example";takes.dispatchEvent(new Event("change"))')
assert '39 of 40' in value('categories') and value('teacherName')=='Jun Park'
click('replayMoment');c.until('Number(document.getElementById("seek").value)>10',8);click('play')
select_style('metal')
assert value('teacherName')=='Rin Vale' and '28 attacks' in value('categories') and 'ms typical spacing' in value('categories')
click('replayMoment');c.until('Number(document.getElementById("seek").value)>1',8);click('play')
results['two_styles_and_bundled_audio_replay']=True
# Seed the sandbox with the WAV bytes of a real and a synthesized performance.
# These are opened via the normal saved-take path, separate from the prepared examples.
for index,(style,wav,expected) in enumerate([('classical','SpanishRomanceDemo.wav','Dynamics'),('metal','MetalStudy.wav','Note endings')]):
 take=f'take-{int(time.time()*1000)}-{index:08x}.wav'
 select_style(style)
 with (ROOT/'GuitarTeacherTwin/AudioResources'/wav).open('rb') as audio:
  subprocess.run(ADB+['shell','-T','run-as',PACKAGE,'sh','-c',f"'cat > files/recordings/{take}'"],stdin=audio,check=True)
 c.js('FretroomNative.takes()');c.until(f'[...document.getElementById("takes").options].some(o=>o.value==={json.dumps(take)})',10)
 select_take(take);assert expected in value('categories'),value('categories')
 assert '39 of 40' not in value('categories')
 if style=='metal':assert '28 attacks' in value('categories') and 'ms' in value('sharedObservation')
results['real_recordings_measured_without_network']=True
c.js('document.getElementById("contextEditor").open=true;document.getElementById("lessonNotes").value="Focus: palm muting in bars 3–4 at 100 BPM. Sixteenth notes."')
click('saveNotes');assert 'Control the mute' in value('exercisePlan') and '100 BPM' in value('categories')
select_style('classical')
assert 'Control the mute' not in value('exercisePlan')
select_style('metal');click('openDrill');assert c.js('document.getElementById("pattern").value==="alternate" && document.getElementById("tempo").value==="100"')
click('hear');c.until('!document.getElementById("exampleStatus").hidden',8);click('stopExample')
adb('shell','am','force-stop',PACKAGE);adb('shell','am','start','-n',PACKAGE+'/com.fretroom.practice.MainActivity');time.sleep(.7);c=connect()
assert value('teacherName')=='Rin Vale';assert 'palm muting' in c.js('document.getElementById("lessonNotes").value')
click('tryExample');assert 'bars 3–4' in value('exercisePlan')
click('clearNotes');assert not c.js('FretroomNative.readNotes("metal")')
results['persistent_style_specific_context_and_drill']=True
results['physical_microphone_tested']=False
(OUT/'android-app-results.json').write_text(json.dumps(results,indent=2)+'\n');print(json.dumps(results,indent=2),flush=True)
