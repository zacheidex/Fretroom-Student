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
# Review the new silent take through the installed build. It must stay tied to its
# take and teacher after a restart. Silent inputs get the local recording guide.
tab('record')
c.js(f'document.getElementById("takes").value={json.dumps(id)};document.getElementById("takes").dispatchEvent(new Event("change"))')
click('analyze')
c.until('!document.getElementById("feedback").hidden',90)
assert 'quiet' in value('sharedObservation').lower()
assert 'Set the level' in value('exercisePlan') and 'Too quiet' in value('categories')
assert c.js('document.querySelectorAll("#teacherCards article").length===4')
click('analyze')
assert value('analyze')=='View teacher feedback'
results['saved_take_review']=True
if c.js("window.FretroomOnDeviceReviews"):
 assert c.js(f'["jun","maya","theo","sora"].every(t=>JSON.parse(FretroomNative.savedReview({json.dumps(id)},t)).coach.source==="on-device")')
 results['on_device_reviews_saved_with_recording']=True

airplane=adb('shell','settings','get','global','airplane_mode_on').decode().strip()
try:
 adb('shell','cmd','connectivity','airplane-mode','enable')
 assert adb('shell','settings','get','global','airplane_mode_on').decode().strip()=='1'
 adb('shell','am','force-stop',PACKAGE)
 adb('shell','am','start','-n',PACKAGE+'/com.fretroom.practice.MainActivity')
 time.sleep(1);c=connect();record_events();tab('record')
 c.until(f'[...document.getElementById("takes").options].some(o=>o.value==={json.dumps(id)})',10)
 c.js(f'document.getElementById("takes").value={json.dumps(id)};document.getElementById("takes").dispatchEvent(new Event("change"))')
 assert c.js('document.querySelectorAll("#teacherCards article").length===4')
 click('analyze');assert value('analyze')=='View teacher feedback'
 assert 'quiet' in value('sharedObservation').lower()
 results['saved_review_after_restart_offline']=True
 click('tryExample')
 c.until('document.getElementById("takes").value==="romance-example"',10)
 assert c.js('document.getElementById("exports").hidden')
 assert c.js('[...document.querySelectorAll("#categories dt")].map(n=>n.textContent).join("/")')=='Tone/Note accuracy/Rhythm/Phrasing'
 assert '39 of 40' in value('categories') and '106 BPM' in value('categories')
 assert '21.1 s' in value('exercisePlan')
 assert c.js('document.querySelectorAll("#exercisePlan>li").length')==3
 c.js('document.querySelector("[data-jump=categoriesTitle]").click()');shot('v06-categories.png')
 c.js('document.querySelector("[data-jump=tipsTitle]").click()');shot('v06-tips.png')
 c.js('document.querySelector("[data-jump=planTitle]").click()');shot('v06-plan.png')
 results['categorized_feedback_and_recording_specific_plan']=True
 observations=[]
 for profile in ['jun','maya','theo','sora']:
  card = f'document.querySelector("[data-teacher={profile}]")'
  observations.append(c.js(card+'.querySelector(".observation").textContent'))
  assert c.js(card+'.querySelector("img").complete && '+card+'.querySelector("img").naturalWidth>0')
  expected=c.js(f'RomanceExample.teachers["{profile}"].listening_point.time')
  c.js(card+'.querySelector(".moments button").click()')
  c.until('document.getElementById("play").textContent==="Ⅱ"',8)
  c.until(f'Number(document.getElementById("seek").value)>=Math.max(0,{expected}-1.3)',6)
  click('play');c.until('document.getElementById("play").textContent==="▷"',5)
 assert len(set(observations))==4
 assert c.js('nativeEvents.every(e=>e.type!=="analysisStarted"&&e.type!=="analysisError")')
 results['four_distinct_offline_example_reviews_with_audio']=True
 # Older reviews held the coach and broad categories without numeric note counts.
 legacy_id='take-1234567890123-12345678.wav'
 c.js(f"""(() => {{
  const id = {json.dumps(legacy_id)};
  const review = {{coach:RomanceExample.teachers.jun,melody:{{status:"recognized"}},timing:{{estimated_bpm:75}},moments:[]}};
  localStorage.setItem("fretroom.review."+id+".jun",JSON.stringify(review));
  Fretroom.event({{type:"takes",takes:[{{id,created:0,duration:15}}],selected:id}});
 }})()""")
 assert 'Opening melody recognized' in value('categories') and '75 BPM' in value('categories')
 assert c.js('document.querySelectorAll("#teacherCards article").length')==1
 # Complete another profile with richer measurements and a pitch-check marker.
 c.js(f"""Fretroom.event({{type:"analysis",id:{json.dumps(legacy_id)},persisted:{{maya:false}},result:{{
  coaches:{{maya:RomanceExample.teachers.maya}},status:"analyzed",
  melody:{{status:"recognized",matched_notes:18,reference_notes:19}},timing:{{estimated_bpm:75}},
  moments:[{{time:3.25,label:"Possible note to check",detected:"A4",expected:"B4"}}]
 }}}})""")
 assert '18 of 19' in value('categories') and 'detected A4' in value('exercisePlan') and 'expected B4' in value('exercisePlan')
 assert c.js('document.querySelectorAll("#teacherCards article").length')==2
 c.js(f'for(const t of ["jun","maya"])localStorage.removeItem("fretroom.review."+{json.dumps(legacy_id)}+"."+t);FretroomNative.takes()')
 results['legacy_partial_and_pitch_specific_plan']=True

finally:
 if airplane!='1':adb('shell','cmd','connectivity','airplane-mode','disable')

for name in ['practice','record','tuner']:
 tab(name);assert c.js('document.documentElement.scrollWidth<=innerWidth');c.js('scrollTo(0,0)');shot('app-'+name+'-v03.png')
results['physical_microphone_tested']=False
(OUT/'android-app-results.json').write_text(json.dumps(results,indent=2)+'\n');print(json.dumps(results,indent=2),flush=True)
