# Fretroom for Android

Install the signed APK on Android 8.0 or newer. Installing over a previous Fretroom release signed with the same key preserves your recordings. [Download the Android release](https://github.com/zacheidex/Fretroom-Student/releases/latest)

## Practice

Choose an arpeggio and tempo. **Hear pattern** plays 12 seconds with the microphone
off; it never scores the example or produces pluck counts. With **Start practice**, stay quiet for two seconds while the microphone calibrates,
then play for 30 seconds. In Tremolo, switch on **Metronome** for one click on each
thumb stroke. Two count-in clicks follow calibration before the 30-second scored run.
Click filtering runs on the live detector input only. The small indicator flashes only on detected attacks.
There is no timer-driven finger animation masquerading as a detected note.

The beginner setting plays one pluck per beat. Turn it off for these pattern speeds.

| Pattern | Open strings | Notes per beat |
| --- | --- | --- |
| P–I–M–A | 6, 3, 2, 1 | 4 |
| P–A–M–I | 6, 1, 2, 3 | 4 |
| P–I–M–A–M–I | 6, 3, 2, 1, 2, 3 | 3; two beats per pattern |
| Tremolo, P–A–M–I | 6, 1, 1, 1 | 4 |

P is thumb, I index, M middle and A ring. String 1 is the thinnest. Tempo assumes
the selected subdivision. Spacing variation is the mean absolute difference
from the median gap. Counts are audio estimates, not verified fingers or a
grade. Other instruments, quiet attacks and phone processing affect them.

## Record

Tap **Record**, play, then **Stop & save**. Use **Import audio** to review an existing phone recording, including AAC. Takes up to five minutes are saved
as mono PCM WAV in the app's private storage. Listen at normal or 75% speed,
seek, **Save to Files**, or **Share** through Android's chooser. Backgrounding
stops and saves capture. An interrupted file is repaired when the app reopens.
Takes are never automatically pruned. Export anything you want to keep after
uninstalling.

## Classical teaching twin and lesson notes

Open **Studio** and record a passage with Jun Park. A connected studio reviews the opening 30 seconds. For longer recordings, tap **Review full take · local AI** to check up to five minutes. Read **Overall feedback**, then tap a marked time to replay a pitch change, unclear melody note, possible buzz or change of pace. In Spanish Romance, the score supports a comparison in BPM. Without a score, the review reports the spacing between plucks.

The playing score gives equal weight to matching the identified melody pitches and keeping beats within 20% of the starting beat length. The review shows both counts. Use **Jump to a moment** for corrections and passages where the melody matched.

Tap **Open drill** on an assignment, or **Practice** beside an observation. In single-note drills, tap a tile for the target sound and play it after calibration. The microphone checks the pitch and advances on a match. P–I–M–A, tremolo and pulse practice follow your detected plucks. The metronome is optional. **Hear the steps** plays both notes of a transition. The tiles give the string and fret for each note.

Use **Lesson notes** to set a goal and tempo, or import a UTF-8 .txt or .md file (up to 16,000 characters and 64 KB). The full notes stay on this device. You can share one written cue with the local AI teacher.

## Tuner

Tap **Start tuner**, then pluck one open string. Automatic selection or a
fixed target supports standard E2–A2–D3–G3–B3–E4 tuning at A=440 Hz. The
needle shows cents sharp/flat; ±5 cents is labeled in tune. Three consistent
pitch frames are needed before a reading appears. Mute other strings. This is
a monophonic tuner, not chord recognition.

## Privacy and implementation

Both classical examples have a prepared AI review. For new takes, the paired APK automatically reviews the first 30 seconds through the laptop’s configured AI teacher when you stop recording. On a public APK, tap **Use my Wi-Fi studio** to use your local Fretroom server. The API key stays on the server. For a studio-specific download, build with `--with-private-studio`. [Private studio setup](../ANDROID.md)

The WebView loads bundled assets only. No remote JavaScript can access its
native bridge. Audio uses a single worker, preventing example playback and
microphone capture from running together. Recording exports use Android's
Storage Access Framework; sharing grants read access to one private WAV URI.
No broad storage permission is requested. Microphone and network are the only
manifest permissions. The release disables WebView debugging and Android backup.

## Build and verify

```sh
python3 Tools/setup-android-toolchain.py
python3 Tools/build-android.py
```

Official Android tools and Java are installed under ignored `Build/`. The APK
is `Build/AndroidApp/release/Fretroom.apk`, also copied to the local demo download folder.
Its SHA-256 is in `apk-info.json`. Preserve the private key and password under
`~/.local/share/fretroom/android-signing/`; neither belongs in the repo or APK.
`--debug` builds the separate `com.fretroom.practice.debug` test package.

```sh
Build/classical-env/bin/python Tools/prepare-pulse-tests.py
python3 Verification/pulse.test.py
Build/classical-env/bin/python Verification/tuner.test.py
python3 Verification/teachers.test.py
Build/classical-env/bin/python Verification/classical.test.py
# With the debug APK running on isolated emulator-5580, ADB server 5038:
python3 Verification/android_app_test.py
```

See [verification](../Verification/ANDROID-APP.md) for results and limitations.
The lesson adapts common patterns described by
[Simon Powis](https://www.classicalguitarcorner.com/right-hand-arpeggios/) and
[Bradford Werner](https://www.thisisclassicalguitar.com/tremolo-for-classical-guitar/).
No paid lesson or video is bundled. Sample credits are in `AudioCredits.txt`.
