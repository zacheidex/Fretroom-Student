# Fretroom for Android

Install the signed APK on Android 8.0 or newer. Installing over a previous Fretroom release signed with the same key preserves your recordings. [Download the Android release](https://github.com/zacheidex/Fretroom-Student/releases/latest)

## Practice

Choose an arpeggio and tempo. **Example** plays 12 seconds with the microphone
off; it never scores the example or produces pluck counts. With **Start practice**, stay quiet for two seconds while the microphone calibrates,
then play for 30 seconds. In Tremolo, switch on **Metronome** for one click on each
thumb stroke. Two count-in clicks follow calibration before the 30-second scored run.
Click filtering runs on the live detector input only. The small indicator flashes only on detected attacks.
There is no timer-driven finger animation masquerading as a detected note.

| Pattern | Open strings | Notes per beat |
| --- | --- | --- |
| P–I–M–A | 6, 3, 2, 1 | 4 |
| P–A–M–I | 6, 1, 2, 3 | 4 |
| P–I–M–A–M–I | 6, 3, 2, 1, 2, 3 | 3; two beats per pattern |
| Alternate picking, down–up | 6, 6, 6, 6 | 4 |
| Tremolo, P–A–M–I | 6, 1, 1, 1 | 4 |

P is thumb, I index, M middle and A ring. String 1 is the thinnest. Tempo assumes
the selected subdivision. Spacing variation is the mean absolute difference
from the median gap. Counts are audio estimates, not verified fingers or a
grade. Other instruments, quiet attacks and phone processing affect them.

## Record

Tap **Record**, play, then **Stop & save**. Takes up to five minutes are saved
as mono PCM WAV in the app's private storage. Listen at normal or 75% speed,
seek, **Save to Files**, or **Share** through Android's chooser. Backgrounding
stops and saves capture. An interrupted file is repaired when the app reopens.
Takes are never automatically pruned. Export anything you want to keep after
uninstalling.

## Feedback and lesson notes

**Studio** opens with Jun Park for classical guitar or Rin Vale for metal. Tap **Record**, play at least two seconds, then **Stop & save**. Feedback appears automatically for the first 30 seconds. Tap a marked time to replay the passage. Change teachers to review the same take through the other teacher’s lens.

Jun connects attack timing and recorded dynamics to a phrasing or voicing exercise. Rin connects spacing and the decay between attacks to a picking or muting exercise. A longer gap can be a rest, an expressive choice, or a missed detection. Tone and fingering prompts are listening exercises. Quiet or unclear recordings get a specific retry exercise. Each teacher also has a playable example. Only the prepared Spanish Romance example and an explicitly requested studio reference comparison can report matched melody notes.

Under **Lesson notes**, paste text or import a UTF-8 .txt or .md file, then tap **Save notes**. The limit is 16,000 characters and 64 KB per file. Keep separate notes for each teacher. For example, “Focus: palm muting in bars 3–4. Sixteenth notes at 100 BPM” selects a muting exercise and a 150 ms timing target. An “Exercise:” line preserves your own teacher’s assignment. **Clear** removes the selected teacher’s notes. Editing notes refreshes the exercise immediately on save. The public app keeps notes, measurements, and recordings on your device.

## Tuner

Tap **Start tuner**, then pluck one open string. Automatic selection or a
fixed target supports standard E2–A2–D3–G3–B3–E4 tuning at A=440 Hz. The
needle shows cents sharp/flat; ±5 cents is labeled in tune. Three consistent
pitch frames are needed before a reading appears. Mute other strings. This is
a monophonic tuner, not chord recognition.

## Privacy and implementation

The public APK keeps recordings and review measurements on the phone. It includes no studio address or API key. The paired build adds **Listen with AI** in Studio. Tapping it sends the first 30 seconds of a saved take through the private computer to GPT-Audio. The model chooses a replay cue, exercise and repetition count. The studio measures brightness and uses Basic Pitch when the Spanish Romance reference is selected. The public APK includes prepared model reviews of both built-in examples. To build that version, configure your studio, then pass `--with-private-studio` to the build script. That APK embeds the studio address. See the [private studio setup](../ANDROID.md).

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
