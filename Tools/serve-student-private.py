"""Serve only the built student demo on a specific private IPv4 address."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import ipaddress
import json
import os
from pathlib import Path
import secrets
import re
import tempfile
import threading
import importlib.util
from urllib.parse import unquote, urlsplit

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--bind", required=True, help="This computer's Wi-Fi IPv4 address")
parser.add_argument("--port", type=int, default=8766)
parser.add_argument("--key-file", type=Path, default=os.environ.get("OPENAI_KEY_FILE"), help="Existing private API key file; never served to clients")
parser.add_argument("--new-link", action="store_true", help="Rotate the private preview link")
args = parser.parse_args()
address = ipaddress.IPv4Address(args.bind)
if not address.is_private or address.is_unspecified or address.is_multicast:
    parser.error("Use a specific private address, not a wildcard or public address.")

root = Path(__file__).resolve().parents[1]
build = root / "Build" / "AndroidStudentDemo"
if not (build / "index.html").is_file():
    parser.error("Run node Tools/build-student-demo.cjs first.")
state = root / "Build" / "private-preview.json"
prefix = "/" + secrets.token_urlsafe(18) + "/"
if state.exists() and not args.new_link:
    try:
        previous=json.loads(state.read_text())
        saved=urlsplit(previous["url"])
        if saved.hostname==args.bind and saved.port==args.port and re.fullmatch(r"/[A-Za-z0-9_-]{24}/",saved.path):
            prefix=saved.path
    except (ValueError,KeyError):
        pass
types = {"index.html": "text/html; charset=utf-8", "icon-512.png": "image/png",
         "manifest.webmanifest": "application/manifest+json", "sw.js": "text/javascript",
         "studio.html":"text/html; charset=utf-8", "classical.html":"text/html; charset=utf-8", "SpanishRomanceDemo.wav":"audio/wav",
         "android.html":"text/html; charset=utf-8", "Fretroom.apk":"application/vnd.android.package-archive",
         "apk-info.json":"application/json; charset=utf-8",
         "SpanishRomancePauseDemo.wav":"audio/wav", "AudioCredits.txt":"text/plain; charset=utf-8"}
from classical_coach import key_from_file, practice_feedback, faculty_feedback, TEACHERS
from collections import OrderedDict
import copy, hashlib
# Bounded in-memory measurement cache lets the same take be reviewed by different teachers.
# The cache contains measurements only and expires on restart; raw uploads remain temporary.
measurement_cache=OrderedDict()
listening_cache=OrderedDict()
api_key=key_from_file(args.key_file)
classical_ready=all(importlib.util.find_spec(module) for module in ("numpy","librosa","soundfile","basic_pitch","onnxruntime"))
work=threading.Semaphore(1)


class Demo(BaseHTTPRequestHandler):
    def json_response(self,status,data):
        body=json.dumps(data,ensure_ascii=False).encode()
        self.send_response(status)
        self.send_header("Content-Type","application/json; charset=utf-8")
        self.send_header("Content-Length",str(len(body)))
        self.send_header("Cache-Control","no-store")
        self.send_header("Referrer-Policy","no-referrer")
        self.end_headers()
        if self.command!="HEAD":
            self.wfile.write(body)

    def do_GET(self):
        path = unquote(urlsplit(self.path).path)
        if path in ("/app", "/studio"):
            self.send_response(302)
            self.send_header("Location", prefix + ("android.html" if path == "/app" else "studio.html"))
            self.send_header("Content-Length", "0")
            self.send_header("Cache-Control", "no-store")
            self.send_header("Referrer-Policy", "no-referrer")
            self.end_headers()
            return
        name = (path[len(prefix):] or "index.html") if path.startswith(prefix) else None
        if name=="api/status":
            self.json_response(200,{"classical_ready":classical_ready,"ai_ready":bool(api_key or os.getenv("FRETROOM_LOCAL_COACH"))})
            return
        if name not in types or not (build/name).is_file():
            self.send_error(404)
            return
        body = (build / name).read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", types[name])
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("Referrer-Policy", "no-referrer")
        self.send_header("X-Content-Type-Options", "nosniff")
        if name=="Fretroom.apk":
            self.send_header("Content-Disposition", 'attachment; filename="Fretroom.apk"')
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(body)

    do_HEAD = do_GET

    def do_POST(self):
        route = urlsplit(self.path).path
        listening = route == prefix+"api/listen"
        if not listening and route != prefix+"api/analyze":
            self.send_error(404)
            return
        host=self.headers.get("Host","")
        origin=self.headers.get("Origin")
        if urlsplit("http://"+host).hostname not in (args.bind,"localhost","127.0.0.1","guitar.local") or (origin and origin!="http://"+host):
            self.json_response(403,{"error":"Open the demo from its private link."})
            return
        try: length=int(self.headers.get("Content-Length","0"))
        except ValueError: length=0
        if not classical_ready:
            self.json_response(503,{"error":"The classical analysis server is not ready."})
            return
        from listening_coach import FULL_MODES
        full = listening and self.headers.get("X-Fretroom-Teachers") in FULL_MODES
        if not 44 <= length <= (58_000_000 if full else 8_000_000):
            self.json_response(413,{"error":"The audio exceeds the size limit for this review."})
            return
        if not work.acquire(blocking=False):
            self.json_response(429,{"error":"Another take is being analyzed. Please try again in a moment."})
            return
        try:
            self.connection.settimeout(30)
            body=self.rfile.read(length)
            if len(body)!=length:
                raise ValueError("The audio upload was interrupted. Please try again.")
            digest=hashlib.sha256(body).hexdigest()
            if listening:
                from listening_coach import listen, read_lesson, MODES, StudioUnavailable
                from soundfile import LibsndfileError
                mode = self.headers.get("X-Fretroom-Teachers")
                if mode not in MODES and mode not in FULL_MODES:
                    raise ValueError("Choose a guitar studio.")
                lesson = read_lesson(self.headers.get("X-Fretroom-Lesson"), "classical")
                lesson_digest = hashlib.sha256(json.dumps(lesson, sort_keys=True).encode()).digest()
                identity = (digest, mode, lesson_digest)
                if identity not in listening_cache:
                    with tempfile.TemporaryDirectory(prefix="fretroom-audio-") as folder:
                        recording = Path(folder)/"opening.wav"
                        recording.write_bytes(body)
                        try:
                            listening_cache[identity] = listen(recording, mode, api_key, lesson)
                        except LibsndfileError:
                            raise ValueError("The studio could not read this WAV recording.") from None
                        except StudioUnavailable as exc:
                            self.json_response(503, {"error":str(exc)})
                            return
                    if len(listening_cache) > 16:
                        listening_cache.popitem(last=False)
                listening_cache.move_to_end(identity)
                self.json_response(200, listening_cache[identity])
                return
            if digest in measurement_cache:
                facts=copy.deepcopy(measurement_cache[digest])
                measurement_cache.move_to_end(digest)
            else:
                with tempfile.TemporaryDirectory(prefix="fretroom-take-") as folder:
                    recording=Path(folder)/"take.wav"
                    recording.write_bytes(body)
                    from classical_analysis import analyze_file
                    facts=analyze_file(recording)
                measurement_cache[digest]=copy.deepcopy(facts)
                while len(measurement_cache)>8:measurement_cache.popitem(last=False)
            sample=self.headers.get("X-Fretroom-Sample")=="true"
            facts["sample"]=sample
            requested = self.headers.get("X-Fretroom-Teachers")
            if requested is not None:
                teachers = requested.split(",")
                facts["coaches"] = faculty_feedback(facts, api_key, teachers, sample=sample)
            else:
                teacher = self.headers.get("X-Fretroom-Teacher", "jun")
                facts["coach"] = practice_feedback(facts, api_key, sample=sample, teacher=teacher)
            self.json_response(200,facts)
        except ValueError as error:
            self.json_response(400,{"error":str(error)[:160]})
        except (BrokenPipeError,ConnectionResetError):
            pass
        except Exception:
            self.json_response(500,{"error":"This recording could not be analyzed. Try a WAV or M4A recording of 15–30 seconds."})
        finally:
            work.release()

    def log_message(self, *_):
        pass  # Do not log the private URL or phone addresses.


server = ThreadingHTTPServer((args.bind, args.port), Demo)
loopback=None
if not address.is_loopback:
    loopback=ThreadingHTTPServer(("127.0.0.1",server.server_port),Demo)
    threading.Thread(target=loopback.serve_forever,daemon=True).start()
url = f"http://{args.bind}:{server.server_port}{prefix}"
with os.fdopen(os.open(state, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
    json.dump({"url": url, "local_url":f"http://localhost:{server.server_port}{prefix}",
               "pid": os.getpid(), "bind": args.bind, "port": server.server_port}, f)
print(f"Private Wi-Fi preview: {url}", flush=True)
print("Sample and recording uploads work here. Use USB localhost for live microphone practice.", flush=True)
coach=os.getenv("FRETROOM_LOCAL_COACH") or ("cloud" if api_key else "offline practice")
print(f"Classical analysis: {'ready' if classical_ready else 'unavailable'}; studio teacher: {coach}",flush=True)
try:
    server.serve_forever()
except KeyboardInterrupt:
    pass
finally:
    server.server_close()
    if loopback:
        loopback.shutdown()
        loopback.server_close()
