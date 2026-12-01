"""Install isolated official Android build tools and a checksum-verified JDK."""
from pathlib import Path
from urllib.request import urlopen, Request
import hashlib, json, os, shutil, tarfile, tempfile, zipfile
import xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/"Build"
SDK=BUILD/"AndroidSDK"
def download(url,path,checksum,algorithm):
    with urlopen(Request(url,headers={"User-Agent":"Fretroom-build/1.0"}),timeout=60) as response, path.open("wb") as output:
        shutil.copyfileobj(response,output)
    if hashlib.new(algorithm,path.read_bytes()).hexdigest()!=checksum:
        path.unlink();raise RuntimeError("Toolchain checksum mismatch")
    print("Verified",path.name,flush=True)
def main():
    SDK.mkdir(parents=True,exist_ok=True)
    repo=ET.fromstring(urlopen("https://dl.google.com/android/repository/repository2-3.xml",timeout=30).read())
    for package,relative,marker in [("platforms;android-35","platforms/android-35","android.jar"),("build-tools;35.0.0","build-tools/35.0.0","aapt2")]:
        destination=SDK/relative
        if (destination/marker).exists():continue
        metadata=next(p for p in repo.findall("remotePackage") if p.attrib["path"]==package)
        archive=next(a for a in metadata.findall("./archives/archive") if a.findtext("host-os") in (None,"linux"))
        with tempfile.TemporaryDirectory(dir=BUILD) as directory:
            directory=Path(directory);file=directory/"tools.zip"
            download("https://dl.google.com/android/repository/"+archive.findtext("complete/url"),file,archive.findtext("complete/checksum"),"sha1")
            unpack=directory/"unpack"
            with zipfile.ZipFile(file) as z:z.extractall(unpack)
            contents=list(unpack.iterdir());assert len(contents)==1
            destination.parent.mkdir(parents=True,exist_ok=True);shutil.move(str(contents[0]),destination)
        if "build-tools" in package:
            for p in destination.iterdir():
                if p.is_file() and (p.suffix=="" or p.name in ("d8","apksigner")):p.chmod(p.stat().st_mode|0o111)
    java=BUILD/"Java17"
    if not (java/"bin/javac").exists():
        url="https://api.github.com/repos/adoptium/temurin17-binaries/releases/latest"
        release=json.load(urlopen(Request(url,headers={"User-Agent":"Fretroom-build"}),timeout=30))
        asset=next(a for a in release["assets"] if a["name"].startswith("OpenJDK17U-jdk_x64_linux_hotspot_") and a["name"].endswith(".tar.gz"))
        checksum=next(a for a in release["assets"] if a["name"]==asset["name"]+".sha256.txt")
        package={"link":asset["browser_download_url"],"checksum":urlopen(checksum["browser_download_url"],timeout=30).read().decode().split()[0]}
        with tempfile.TemporaryDirectory(dir=BUILD) as directory:
            directory=Path(directory);file=directory/"jdk.tar.gz"
            download(package["link"],file,package["checksum"],"sha256")
            unpack=directory/"unpack"
            with tarfile.open(file) as t:t.extractall(unpack,filter="data")
            contents=list(unpack.iterdir());assert len(contents)==1;shutil.move(str(contents[0]),java)
        (BUILD/"java-toolchain.json").write_text(json.dumps({"version":release["tag_name"],"sha256":package["checksum"],"source":package["link"]},indent=2)+"\n")
    print("Android build tools and JDK ready.")
if __name__=="__main__":main()
