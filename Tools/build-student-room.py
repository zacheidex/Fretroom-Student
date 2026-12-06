"""Build the same self-contained student room for the Apple target and projector."""
import base64
import hashlib
import json
from pathlib import Path
import wave
from array import array

ROOT = Path(__file__).resolve().parents[1]
app = ROOT / "GuitarTeacherTwin"
android = ROOT / "Android/app/src/main/assets"
room = ROOT / "StudentRoom"
audio = app / "AudioResources"
def b64(path):
    return base64.b64encode(path.read_bytes()).decode()
def script(source):
    return "<script>\n" + source.replace("</script", "<\\/script") + "\n</script>"
example = json.loads((ROOT / "Android/spanish-romance-example.json").read_text())
clip = audio / "SpanishRomanceDemo.wav"
assert hashlib.sha256(clip.read_bytes()).hexdigest() == example["audio_sha256"]
with wave.open(str(clip)) as f:
    assert f.getnchannels() == 1 and f.getsampwidth() == 2
    pcm = array("h", f.readframes(f.getnframes()))
peaks = [max(map(abs, pcm[i*len(pcm)//128:(i+1)*len(pcm)//128])) for i in range(128)]
portraits = {"jun":"TeacherPortrait.imageset/jun-studio.jpg","metal":"MetalPortrait.imageset/portrait.jpg"}
media = {"portraits":{k:"data:image/jpeg;base64,"+b64(app/"Assets.xcassets"/v) for k,v in portraits.items()},
         "romance":"data:audio/wav;base64,"+b64(clip),"metal":"data:audio/wav;base64,"+b64(audio/"MetalStudy.wav"),"noteStudy":"data:audio/wav;base64,"+b64(audio/"RomanceNoteStudy.wav"),"steel":b64(audio/"SteelStrings.wav"),
         "wave":[round(x/max(peaks),3) for x in peaks]}
html = (android/"index.html").read_text()
html = html.replace('<link rel="stylesheet" href="practice.css">', "<style>"+(android/"practice.css").read_text()+(room/"room.css").read_text()+"</style>")
html = html.replace('<span id="headerLabel">Practice</span>','<span id="headerLabel">Practice</span><button id="screenMode" hidden>Full screen</button>')

html = html.replace('<button id="tryExample"', '<button id="importTake" class="text-button">Import audio</button><input type="file" id="importFile" accept="audio/*,.wav,.mp3,.m4a" hidden><button id="tryExample"')
html = html.replace('<details class="privacy">', '<details id="studioSettings" class="privacy" hidden><summary>Private review server</summary><label for="studioAddress">Studio address for new recordings</label><input id="studioAddress" type="url" placeholder="Enter your private studio link"><p>Connecting a studio enables automatic AI review of the first 30 seconds of new recordings and imports.</p></details><details class="privacy">')
html = html.replace('<div class="play-row">','<canvas id="roomWave" width="640" height="64" role="img"></canvas><div class="play-row">')
ui=(android/"practice.js").read_text()
examples=json.loads((ROOT/"Android/student-examples.json").read_text())
for key,name in [("romance-example","SpanishRomanceDemo.wav"),("metal-example","MetalStudy.wav"),("note-example","RomanceNoteStudy.wav")]:
    assert hashlib.sha256((audio/name).read_bytes()).hexdigest()==examples[key]["audio_sha256"]
listening=json.loads((ROOT/"Android/listening-examples.json").read_text())
assert all(listening[k]["audio_sha256"]==take["audio_sha256"] for k,take in examples.items())
parts = ["window.TeacherExercises="+(room/"teacher-library.json").read_text()+";window.ListeningExamples="+json.dumps(listening)+";window.FretroomOnDeviceReviews=true;window.StudioExamples="+json.dumps(examples)+";window.RomanceExample="+json.dumps({"facts":example["facts"]})+";window.StudentMedia="+json.dumps(media)+";",
         (app/"BrowserPractice/pitch.js").read_text(),(room/"review.js").read_text(),(room/"pulse.js").read_text(),
         (room/"bridge.js").read_text(),ui,(room/"screen.js").read_text()]
html=html.replace('<script src="example.js"></script><script src="review.js"></script><script src="practice.js"></script>',"".join(map(script,parts)))
dest=app/"StudentRoom.html"
html=html.replace('<title>Fretroom</title>','<title>Fretroom Studio</title><meta name="apple-mobile-web-app-capable" content="yes"><meta name="apple-mobile-web-app-title" content="Fretroom">')
dest.write_text(html)
stage=ROOT/"Build/AndroidStudentDemo"
stage.mkdir(parents=True,exist_ok=True)
(stage/"studio.html").write_text(html.replace("</head>", '<link rel="apple-touch-icon" href="./icon-512.png"></head>'))
print(f"Built {dest.name} ({len(html.encode()):,} bytes)")
