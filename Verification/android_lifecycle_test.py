"""Permission handoff, rapid stop, replay and interrupted-take recovery in the test emulator."""
from pathlib import Path
import subprocess,time,sys,json,io,wave,xml.etree.ElementTree as ET,re
from android_cdp import Chrome
ROOT=Path(__file__).resolve().parents[1];ADB=[str(ROOT/'Build/AndroidSDK/platform-tools/adb'),'-P','5038','-s','emulator-5580'];PACKAGE='com.fretroom.practice.debug'
def adb(*args):return subprocess.check_output(ADB+list(args))
def launch():
 adb('shell','am','start','-n',PACKAGE+'/com.fretroom.practice.MainActivity');time.sleep(1)
 pid=adb('shell','pidof',PACKAGE).decode().strip();adb('forward','tcp:9224','localabstract:webview_devtools_remote_'+pid);c=Chrome();c.until('typeof window.Fretroom?.event==="function" && document.getElementById("start")!==null',10);return c
def reset_permission_prompt():
 adb('shell','pm','revoke',PACKAGE,'android.permission.RECORD_AUDIO')
 adb('shell','pm','clear-permission-flags',PACKAGE,'android.permission.RECORD_AUDIO','user-set','user-fixed')
adb('shell','input','keyevent','KEYCODE_WAKEUP');adb('shell','wm','dismiss-keyguard')
adb('install','-r',str(ROOT/'Build/AndroidApp/debug/Fretroom-debug.apk'));reset_permission_prompt()
c=launch();c.js('document.querySelector("[data-tab=practice]").click();document.getElementById("start").click()');time.sleep(.6)
adb('shell','uiautomator','dump','/sdcard/window.xml');root=ET.fromstring(adb('shell','cat','/sdcard/window.xml'))
button=next(n for n in root.iter('node') if n.attrib.get('resource-id','').endswith('permission_allow_foreground_only_button'))
x1,y1,x2,y2=map(int,re.findall(r'\d+',button.attrib['bounds']));adb('shell','input','tap',str((x1+x2)//2),str((y1+y2)//2))
c.until('document.getElementById("guidance").textContent==="Play the pattern"',15);c.js('document.getElementById("stop").click()');c.until('!document.getElementById("start").disabled',10);print('PASS permission grant starts capture',flush=True)
c.js('document.querySelector("[data-tab=record]").click();document.getElementById("record").click()');c.until('document.getElementById("recordStatus").textContent==="Recording…"&&!document.getElementById("record").disabled',10);c.js('document.getElementById("record").click()');c.until('document.getElementById("record").textContent.includes("Record")&&!document.getElementById("record").disabled',10);print('PASS rapid stop leaves recorder usable',flush=True)
c.js('FretroomNative.takes()');time.sleep(.3);options=c.js('[...document.getElementById("takes").options].map(e=>({id:e.value,text:e.textContent}))');chosen=next(x['id'] for x in options if '0:03' in x['text'])
c.js(f'document.getElementById("takes").value={json.dumps(chosen)};document.getElementById("takes").dispatchEvent(new Event("change"));document.getElementById("play").click()');c.until('document.getElementById("play").textContent==="Ⅱ"',8);c.until('document.getElementById("play").textContent==="▷"&&Number(document.getElementById("seek").value)===0',12);print('PASS completed playback resets for replay',flush=True)
adb('shell','am','force-stop',PACKAGE);source=(ROOT/'GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav').read_bytes();part=ROOT/'Build/AndroidApp/take-1796147100000-abcd1234.part';part.write_bytes(source[:44144])
adb('push',str(part),'/data/local/tmp/'+part.name);adb('shell','run-as',PACKAGE,'cp','/data/local/tmp/'+part.name,'files/recordings/'+part.name);c=launch()
recovered=adb('exec-out','run-as',PACKAGE,'cat','files/recordings/'+part.name.replace('.part','.wav'));f=wave.open(io.BytesIO(recovered));assert f.getnframes()==22050 and len(recovered)==44144;print('PASS interrupted WAV recovered with correct header',flush=True)
# Denial is actionable and never starts the microphone.
reset_permission_prompt();c=launch();c.js('document.querySelector("[data-tab=practice]").click();document.getElementById("start").click()');time.sleep(.7)
adb('shell','uiautomator','dump','/sdcard/window.xml');root=ET.fromstring(adb('shell','cat','/sdcard/window.xml'))
button=next((n for n in root.iter('node') if 'permission_deny' in n.attrib.get('resource-id','')),None)
if button is not None:
 x1,y1,x2,y2=map(int,re.findall(r'\d+',button.attrib['bounds']));adb('shell','input','tap',str((x1+x2)//2),str((y1+y2)//2))
c.until('document.getElementById("notice").textContent.includes("Allow microphone")',10);assert not c.js('document.getElementById("hear").disabled');print('PASS permission denial leaves example usable',flush=True)
adb('shell','pm','grant',PACKAGE,'android.permission.RECORD_AUDIO')
(ROOT/'Build/AndroidApp/lifecycle-checks.json').write_text(json.dumps({'permission_grant_starts_capture':True,'permission_denial_actionable':True,'rapid_record_stop_usable':True,'replay_resets_position':True,'interrupted_wav_recovered':True})+'\n')
