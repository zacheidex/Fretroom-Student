# Android app and private practice room

The public Android release includes two practice teachers, classical arpeggios, alternate picking, tremolo, tuning, and recording. New takes are reviewed on the phone, and each teacher uses their own set of lesson notes to suggest exercises. [Download the release](https://github.com/zacheidex/Fretroom-Student/releases/latest) · [Android instructions](Android/README.md)

The following setup is for the optional self-hosted studio and its browser app. Android builds made with `--with-private-studio` can request a melody review from that server.

The student browser app also has a **Spanish Romance** practice view. Record
15–30 seconds of the opening on an Android phone, upload it, replay suggested
moments, and follow a short practice plan. The existing single-note classroom
is still available from the link in the header.

## Try the running demo

The private server is managed by the local user service `fretroom-demo.service`.
The current link is stored in `Build/private-preview.json`. Append
`classical.html` to its `url` value, or use the private link supplied separately.
The URL is intentionally not committed to the repository.

1. Put the phone on the same trusted Wi-Fi as the computer. Keep the computer on.
2. Open the classical practice link in Android Chrome.
3. Tap **Example performance** to analyze a real 24-second guitar recording.
4. Tap **Example with a pause** to see a known, deliberately inserted pause.
5. Record the opening in the phone's Voice Recorder app. Save 15–30 seconds as
   M4A, WAV or MP3, then tap **Choose a recording** and **Analyze take**.
6. Use **Play this moment**, **Loop section**, and the playback speed control.
   Read the three-step practice plan. **Save feedback** downloads a text copy.

The sample is clearly marked as an example. The inserted pause was added by us;
it is not a mistake by the original performer. No overall performance grade is
shown for an accompanied classical piece.

If a phone recorder saves in a private app folder, use its Share/Save-to-Files
option first, then choose the file from Downloads or Audio. Supported formats
depend on the browser's audio decoder. Record from the beginning of the minor
section, with the melody and arpeggio together; this demo does not follow the
whole piece or a different arrangement reliably.

## Private live recording over USB

The Wi-Fi HTTP link supports audio uploads and the examples. Chrome only
permits live microphone capture in a secure context, such as localhost.
For live recording without publishing the app:

1. Enable USB debugging on the Android phone, connect a USB data cable, and
   approve this computer on the unlocked phone.
2. In desktop Chrome, open `chrome://inspect/#devices`. Enable USB discovery.
3. Under **Port forwarding**, map device port **8766** to **localhost:8766**.
4. Open the `local_url` from `Build/private-preview.json`, with `classical.html`
   appended, in Chrome on the phone. Allow microphone access when asked.
5. Tap **Record a take**, play, then **Finish recording** and **Analyze take**.
   Recording automatically ends at 45 seconds.

Alternatively, if ADB is already configured, use `adb reverse tcp:8766 tcp:8766`
with the intended phone selected. The server listens on loopback as well as
the selected Wi-Fi address. Disconnecting USB ends this forwarding connection.
See [Chrome's port-forwarding documentation](https://developer.chrome.com/docs/devtools/remote-debugging/local-server).

## Setup on a development computer

Node.js 20+ builds the browser assets without npm dependencies. Classical
analysis uses Python 3.11 and an isolated environment:

```sh
python3.11 -m venv Build/classical-env
Build/classical-env/bin/python -m pip install -r Tools/requirements-classical.txt
Build/classical-env/bin/python -m pip install --no-deps basic-pitch==0.4.0
node Tools/build-student-demo.cjs
```

Basic Pitch is explicitly run through ONNX Runtime. TensorFlow, CoreML and
TFLite are not used; its warnings about those optional runtimes can be ignored.
The ONNX model is included in the Basic Pitch package. The audio examples are
included in the repository; regenerating them is not required for normal use.

Start the private server, replacing the example with this computer's private
Wi-Fi IPv4 address and the path of an existing, permission-restricted key file:

```sh
Build/classical-env/bin/python Tools/serve-student-private.py \
  --bind 192.168.1.20 --key-file /path/to/private/api-key-file
```

Omit `--key-file` for local practice suggestions, or use `OPENAI_API_KEY` from
the process environment. Never put a key in browser code. The current machine
reads the existing key file supplied by its owner; no key is in this repository.
Use `--new-link` to rotate the random private URL.

On the prepared demo computer:

```sh
systemctl --user status fretroom-demo.service
systemctl --user restart fretroom-demo.service
systemctl --user stop fretroom-demo.service
```

Rebuild after HTML/JavaScript changes and restart after Python changes. Refresh
the phone page. If the computer's Wi-Fi address changes, update `--bind` in the
local service and restart it; a new private link is then generated.

## Listen with AI in the student studio

In a connected studio, saving or importing a new take automatically submits its first 30 seconds for AI review. For longer takes, **Review full take · local AI** sends up to five minutes to the local teacher. Classical mode compares the minor section of Spanish Romance by default. Uncheck the score option for free practice. Previously saved takes can be reviewed individually. A successful review stays on the device and can be reopened offline. The teaching twin receives the exercise focus, tempo and last practiced exercise. Enabling the written-cue option sends one saved goal line to the local studio. Cloud audio requests omit the student’s lesson context.

For a local teacher, install Ollama on the studio computer and pull the model once:

```sh
ollama pull qwen3:14b
FRETROOM_LOCAL_COACH=qwen3:14b Build/classical-env/bin/python Tools/serve-student-private.py --bind 192.168.1.20 --port 8767
```

The studio uses Basic Pitch to follow the score and measures attacks and brightness in the recording. Qwen3 reads these observations and writes an exercise. It runs through the loopback Ollama API at port 11434. Set `FRETROOM_OLLAMA_PORT` when using another loopback port. The model unloads after 45 seconds of inactivity. A local review uses no API credits.

With an OpenAI key, GPT-Realtime-2.1 can hear 24 kHz mono audio directly. When both teachers are configured, the studio tries the local teacher first and calls OpenAI if local inference fails. For exclusively local review, omit the key file and leave `OPENAI_API_KEY` and `OPENAI_KEY_FILE` unset. Cloud requests reserve $0.045 against the studio’s $2 listening allowance and reconcile returned token counts. The review names the model that answered. All three built-in examples have saved AI reviews. [Listening checks and model comparison](Verification/LISTENING.md)

A paired Android installation connects directly to its studio. A public Android installation can opt in with **Use my Wi-Fi studio** when the server is advertised on the LAN as `guitar.local` on port 8767. The iOS project accepts the studio URL in **Private review server**.

## How the original classical review page works

- The browser decodes the recording and sends mono 22.05 kHz PCM audio to the
  private computer. It selects the stronger channel to avoid stereo phase
  cancellation. Accepted takes are 2–60 seconds, up to 32 MB before decoding.
- Spotify's [Basic Pitch](https://github.com/spotify/basic-pitch) estimates
  polyphonic notes. Conservative alignment follows the opening melody and
  searches transpositions from −5 to +5 semitones. Extra accompaniment notes
  are not counted as mistakes. A possible note change needs support from the
  neighboring melody notes and must be confirmed by listening.
- Local onset analysis estimates pluck spacing. Approximate BPM assumes three
  arpeggio plucks per beat. Long gaps can also be rubato or missed quiet plucks.
  Unstable timing is shown as uncertain, with numerical spacing and gap advice
  withheld. Very quiet or unrelated audio receives a request for a clearer take.
- Optional OpenAI advice turns these measurements into three short practice
  steps. It receives **no audio**, only the summary. It is instructed not to
  infer tone, buzzing, fingering, hand position or an overall grade.
- If the API fails or the measurements are too uncertain, local advice remains
  available. Measured feedback does not depend on an AI response succeeding.

The key stays in the server process. Uploaded audio is processed in temporary
files and removed after analysis; the original remains on the phone. OpenAI
requests use `store: false`; that is not a claim of zero provider retention.
Only aggregate request/token/cost counts are saved locally in
`Build/openai-demo-usage.json`. The demo allows at most 100 AI requests and has
an estimated $2 budget guard. The current model is `gpt-5.4-mini-2026-03-17`.

The private server exposes only an allowlist of demo assets behind a random
URL, plus the analysis endpoints. No public hosting or router forwarding is
configured. The LAN HTTP connection is not encrypted; use trusted home Wi-Fi
or the USB localhost connection. The classical view requires the server and
does not analyze audio offline.

## Original single-note classroom

`index.html` can run as a standalone local HTML file or on a static server.
**Analyze sample recording** produces 83% pitch and 80% rhythm, with a changed
third note and late attack. It supports `.fretroom` course import, `.fretreview`
result export, three interface languages and slower practice. Sample results
cannot be submitted as a student's own performance.

The single-note page has a manifest and service worker for installation and
offline caching on a supported secure origin. Those capabilities do not make
the separate classical server available offline. That classroom remains a browser view; teacher authoring and student management
remain Apple-native features. The new Android APK is documented separately.

## Verification

```sh
Build/classical-env/bin/python Tools/prepare-classical-demo.py
Build/classical-env/bin/python Verification/classical.test.py
node --test Verification/browser.test.cjs
node Verification/student-demo.cjs
node Verification/classical-browser.cjs
```

The final command requires the running private server and checks actual API
coaching when configured. The first command downloads the attributed CC0 source
only if missing, regenerates the examples, and creates controlled fixtures.
Set `CHROME_BIN` if desktop Chrome is not available as `google-chrome`.

See [the verification report](Verification/CLASSICAL.md) for measured results,
Android emulator checks, screenshots and limitations.
