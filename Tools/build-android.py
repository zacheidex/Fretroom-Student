"""Build a locally signed Android APK using the official standalone SDK tools.

No Gradle or cloud build service. The optional private review uses network access; no API key is bundled.
"""
from pathlib import Path
from xml.etree import ElementTree
import argparse,hashlib,json,os,secrets,shutil,subprocess,zipfile
from urllib.parse import urlsplit
from xml.sax.saxutils import escape
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument("--debug",action="store_true")
parser.add_argument("--with-private-studio",action="store_true",help="Include this computer’s private studio link for a LAN-only build.")
args=parser.parse_args()
BUILD=ROOT/"Build/AndroidApp"/("debug" if args.debug else "release")
SDK=ROOT/"Build/AndroidSDK";JAVA=ROOT/"Build/Java17";TOOLS=SDK/"build-tools/35.0.0";ANDROID=SDK/"platforms/android-35/android.jar"
if not (JAVA/"bin/javac").exists() or not ANDROID.exists():raise SystemExit("Run python3 Tools/setup-android-toolchain.py first")
SRC=ROOT/"Android/app/src/main"
for name in ("assets","res","classes","dex"):
    if (BUILD/name).exists():shutil.rmtree(BUILD/name)
BUILD.mkdir(parents=True,exist_ok=True)
env=os.environ.copy();env["JAVA_HOME"]=str(JAVA);env["PATH"]=str(JAVA/"bin")+os.pathsep+env.get("PATH","")
def run(*command):subprocess.run([str(x) for x in command],env=env,check=True)
assets=BUILD/"assets";shutil.copytree(SRC/"assets",assets,dirs_exist_ok=True,ignore=shutil.ignore_patterns("private-room.json"))
shutil.copy2(ROOT/"StudentRoom/review.js", assets/"review.js")
for name in ["SteelStrings.wav","SpanishRomanceDemo.wav","MetalStudy.wav","RomanceNoteStudy.wav","AudioCredits.txt"]:shutil.copy2(ROOT/"GuitarTeacherTwin/AudioResources"/name,assets/name)
portraits = {
    "jun":"TeacherPortrait.imageset/jun-studio.jpg",
    "metal":"MetalPortrait.imageset/portrait.jpg",
}
(assets / "portraits").mkdir(exist_ok=True)
for teacher, source in portraits.items():
    shutil.copy2(ROOT / "GuitarTeacherTwin/Assets.xcassets" / source, assets / "portraits" / (teacher + ".jpg"))

example = json.loads((ROOT / "Android/spanish-romance-example.json").read_text())
audio_digest = hashlib.sha256((assets / "SpanishRomanceDemo.wav").read_bytes()).hexdigest()
if audio_digest != example["audio_sha256"]:
    raise SystemExit("Rebuild the offline example with Tools/prepare-android-example.py")
examples = json.loads((ROOT / "Android/student-examples.json").read_text())
for key,file in [("romance-example","SpanishRomanceDemo.wav"),("metal-example","MetalStudy.wav"),("note-example","RomanceNoteStudy.wav")]:
    if hashlib.sha256((assets/file).read_bytes()).hexdigest()!=examples[key]["audio_sha256"]:
        raise SystemExit("Regenerate the example measurements with node Tools/measure-studio-examples.cjs")
listening = json.loads((ROOT/"Android/listening-examples.json").read_text())
for key, take in examples.items():
    if listening[key]["audio_sha256"] != take["audio_sha256"]:
        raise ValueError("The prepared model review belongs to a different recording.")
(assets / "example.js").write_text("window.RomanceExample = " + json.dumps({"facts":example["facts"]}) + ";\nwindow.StudioExamples=" + json.dumps(examples) + ";\n" +
    "window.TeacherExercises=" + (ROOT/"StudentRoom/teacher-library.json").read_text() + ";\n" +
    "window.ListeningExamples=" + json.dumps(listening) + ";\n" +
    "window.FretroomOnDeviceReviews = " + json.dumps(not args.with_private_studio) + ";\n")

state=ROOT/"Build/private-preview.json"
room=assets/"private-room.json"
if args.with_private_studio:
    if not state.is_file():raise SystemExit("Start the private studio server before building with --with-private-studio.")
    room.write_text(json.dumps({"url":json.loads(state.read_text())["url"]+"classical.html"}))
res=BUILD/"res";shutil.copytree(SRC/"res",res,dirs_exist_ok=True)
(res/"xml").mkdir(exist_ok=True)
# Permit only the named local studio or the host in a paired build.
host=urlsplit(json.loads(room.read_text())["url"]).hostname if room.exists() else "guitar.local"
exception='<domain-config cleartextTrafficPermitted="true"><domain includeSubdomains="false">'+escape(host)+'</domain></domain-config>' if host else ''
(res/"xml/network_security_config.xml").write_text('<network-security-config><base-config cleartextTrafficPermitted="false"/>'+exception+'</network-security-config>')
(res/"mipmap-hdpi").mkdir(exist_ok=True);shutil.copy2(ROOT/"GuitarTeacherTwin/Assets.xcassets/AppIcon.appiconset/mac-512.png",res/"mipmap-hdpi/ic_launcher.png")
manifest=(SRC/"AndroidManifest.xml").read_text()
if args.debug:manifest=manifest.replace('package="com.fretroom.practice"','package="com.fretroom.practice.debug"').replace('android:debuggable="false"','android:debuggable="true"').replace('android:label="Fretroom"','android:label="Fretroom Preview"').replace('android:authorities="com.fretroom.practice.takes"','android:authorities="com.fretroom.practice.debug.takes"')
(BUILD/"AndroidManifest.xml").write_text(manifest)
run(TOOLS/"aapt2","compile","--dir",res,"-o",BUILD/"resources.zip")
run(TOOLS/"aapt2","link","-0","wav","--manifest",BUILD/"AndroidManifest.xml","-I",ANDROID,"-A",assets,"-o",BUILD/"base.apk",BUILD/"resources.zip")
classes=BUILD/"classes";classes.mkdir(exist_ok=True)
run(JAVA/"bin/javac","-source","8","-target","8","-bootclasspath",str(ANDROID)+os.pathsep+str(TOOLS/"core-lambda-stubs.jar"),"-d",classes,*sorted(SRC.glob("java/**/*.java")))
run(JAVA/"bin/jar","cf",BUILD/"classes.jar","-C",classes,".")
dex=BUILD/"dex";dex.mkdir(exist_ok=True)
run(TOOLS/"d8","--lib",ANDROID,"--min-api","26","--output",dex,BUILD/"classes.jar")
shutil.copy2(BUILD/"base.apk",BUILD/"unsigned.apk")
with zipfile.ZipFile(BUILD/"unsigned.apk","a",zipfile.ZIP_DEFLATED) as archive:
    for file in dex.glob("*.dex"):archive.write(file,file.name)
run(TOOLS/"zipalign","-p","-f","4",BUILD/"unsigned.apk",BUILD/"aligned.apk")
signing=Path.home()/".local/share/fretroom/android-signing";signing.mkdir(parents=True,exist_ok=True,mode=0o700);signing.chmod(0o700)
key=signing/"release.p12";password=signing/"password"
if key.exists()!=password.exists():raise SystemExit("Signing files are incomplete; preserve the existing key and restore its password")
if not key.exists():
    secret=secrets.token_urlsafe(40);password.write_text(secret);password.chmod(0o600);env["FRETROOM_SIGNING_PASS"]=secret
    run(JAVA/"bin/keytool","-genkeypair","-keystore",key,"-storetype","PKCS12","-alias","fretroom","-keyalg","RSA","-keysize","3072","-validity","10000","-dname","CN=Fretroom Private Preview","-storepass:env","FRETROOM_SIGNING_PASS","-keypass:env","FRETROOM_SIGNING_PASS")
    key.chmod(0o600)
else:env["FRETROOM_SIGNING_PASS"]=password.read_text().strip()
apk=BUILD/("Fretroom-debug.apk" if args.debug else "Fretroom.apk")
run(TOOLS/"apksigner","sign","--ks",key,"--ks-key-alias","fretroom","--ks-pass","env:FRETROOM_SIGNING_PASS","--key-pass","env:FRETROOM_SIGNING_PASS","--out",apk,BUILD/"aligned.apk")
run(TOOLS/"apksigner","verify",apk)
metadata={"file":apk.name,"version":ElementTree.fromstring(manifest).attrib["{http://schemas.android.com/apk/res/android}versionName"],"bytes":apk.stat().st_size,"sha256":hashlib.sha256(apk.read_bytes()).hexdigest(),"min_android":"8.0","target_api":35,"debug":args.debug}
(BUILD/"apk-info.json").write_text(json.dumps(metadata,indent=2)+"\n")
if not args.debug:
    destination=ROOT/"Build/AndroidStudentDemo";destination.mkdir(parents=True,exist_ok=True)
    shutil.copy2(ROOT/"Android/download.html",destination/"android.html");shutil.copy2(apk,destination/"Fretroom.apk");shutil.copy2(BUILD/"apk-info.json",destination/"apk-info.json")
print(json.dumps(metadata,indent=2))
