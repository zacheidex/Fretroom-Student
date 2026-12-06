"""Package the release APK, the iOS project and the PowerPoint for Teams."""
from pathlib import Path
import argparse
import shutil
import zipfile
import hashlib
import json
from tempfile import TemporaryDirectory

parser=argparse.ArgumentParser()
parser.add_argument('destination',type=Path)
parser.add_argument("--apps-only",action="store_true",help="Prepare the public mobile release without presentation materials.")
args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
build=root/'Build/Presentation'
destination=args.destination
destination.mkdir(parents=True,exist_ok=True)
ios=destination/'Fretroom iOS Project.zip'
with zipfile.ZipFile(ios,'w',zipfile.ZIP_DEFLATED,compresslevel=7) as out:
    out.write(root/'StudentRoom/IOS-README.txt','Fretroom iOS/START HERE.txt')
    for folder in ['Configuration','GuitarTeacherTwin','GuitarTeacherTwinTests','GuitarTeacherTwinUITests','GuitarTeacherTwin.xcodeproj']:
        for p in sorted((root/folder).rglob('*')):
            if p.is_file() and not any(part.startswith('.') or part=='xcuserdata' for part in p.relative_to(root).parts):
                out.write(p,'Fretroom iOS/'+str(p.relative_to(root)))
    editable=[root/'Tools/build-student-room.py',root/'Android/spanish-romance-example.json',root/'Android/student-examples.json',root/'Android/listening-examples.json']
    editable.extend((root/'StudentRoom').glob('*.js'))
    editable.extend([root/'StudentRoom/room.css',root/'StudentRoom/teacher-library.json'])
    editable.extend((root/'Android/app/src/main/assets').glob('*'))
    for p in sorted(editable):
        out.write(p,'Fretroom iOS/'+str(p.relative_to(root)))
android=root/'Build/AndroidApp/release'
metadata=json.loads((android/'apk-info.json').read_text())
apk=android/'Fretroom.apk'
if metadata['debug'] or hashlib.sha256(apk.read_bytes()).hexdigest()!=metadata['sha256']:
    raise ValueError("The Android release APK does not match its signed-build metadata.")
if args.apps_only:
    shutil.copy2(apk,destination/f"Fretroom-{metadata['version']}.apk")
    print(destination)
    raise SystemExit(0)
slides=build/'Fretroom Guitar Teacher Pitch.pptx'
with zipfile.ZipFile(slides) as deck:
    for member in deck.namelist():
        if member.startswith('ppt/media/') and Path(member).suffix.lower() not in {'.png','.jpg','.jpeg','.svg','.emf','.wmf'}:
            raise ValueError(f"Expected a still-image slide deck, found {member}")
deliverables={f"Fretroom-{metadata['version']}.apk":apk, slides.name:slides, ios.name:ios}
kit=destination.parent/'Fretroom Teams Kit.zip'
with TemporaryDirectory(dir=destination.parent) as tmp:
    staged=Path(tmp)/kit.name
    with zipfile.ZipFile(staged,'w',zipfile.ZIP_DEFLATED,compresslevel=7) as out:
        for name,src in deliverables.items():out.write(src,name)
    with zipfile.ZipFile(staged) as out:
        if set(out.namelist())!=set(deliverables) or out.testzip():
            raise ValueError("Unexpected Teams archive contents.")
        for name,src in deliverables.items():
            if out.read(name)!=src.read_bytes():raise ValueError(f"Archive verification failed for {name}")
    for name,src in deliverables.items():
        target=destination/name
        if src!=target:shutil.copy2(src,target)
    staged.replace(kit)
print(kit)
