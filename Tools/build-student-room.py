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
portraits = {"jun":"TeacherPortrait.imageset/jun-studio.jpg","maya":"MayaPortrait.imageset/portrait.jpg",
            "theo":"TheoPortrait.imageset/portrait.jpg","sora":"SoraPortrait.imageset/portrait.jpg"}
media = {"portraits":{k:"data:image/jpeg;base64,"+b64(app/"Assets.xcassets"/v) for k,v in portraits.items()},
         "romance":"data:audio/wav;base64,"+b64(clip),"steel":b64(audio/"SteelStrings.wav"),
         "wave":[round(x/max(peaks),3) for x in peaks]}
html = (android/"index.html").read_text()
html = html.replace('<link rel="stylesheet" href="practice.css">', "<style>"+(android/"practice.css").read_text()+(room/"room.css").read_text()+"</style>")
html = html.replace('<span id="headerLabel">Practice</span>','<span id="headerLabel">Practice</span><button id="screenMode" hidden>Full screen</button>')
html = html.replace('<h1>Record</h1>','<h1>Spanish Romance</h1>').replace('<h2>Spanish Romance</h2>','<h2>Record a take</h2>')
html = html.replace('<button id="tryExample"', '<button id="importTake" class="text-button">Import audio</button><input type="file" id="importFile" accept="audio/*,.wav,.mp3,.m4a" hidden><button id="tryExample"')
html = html.replace('<details class="privacy">', '<details id="studioSettings" class="privacy" hidden><summary>Private review server</summary><label for="studioAddress">Studio address for new recordings</label><input id="studioAddress" type="url" placeholder="Enter your private studio link"><p>Leave blank for on-device timing feedback. With a studio connected, Review sends up to 30 seconds for melody and timing analysis.</p></details><details class="privacy">')
html = html.replace('<div class="play-row">','<canvas id="roomWave" width="640" height="64" role="img"></canvas><div class="play-row">')
html = html.replace('Saved on your phone','Saved on this device').replace('The public app estimates timing on this device. In a build connected to a studio, requesting a review sends its server up to 30 seconds for melody and timing analysis.',
   'The portable room estimates pluck timing on this device. The connected studio sends the first 30 seconds to its private review server when you request feedback. The bundled example includes a prepared melody and timing analysis.').replace('Takes stay in Fretroom until you uninstall it.', 'Takes are saved in this app or browser.')
ui=(android/"practice.js").read_text().replace('"portraits/" + id + ".jpg"','StudentMedia.portraits[id]').replace('saved on this phone','saved on this device').replace('First 30 sec · same Wi-Fi as your computer','First 30 sec · opening review')
parts = ["window.RomanceExample="+json.dumps(example)+";window.StudentMedia="+json.dumps(media)+";",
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
