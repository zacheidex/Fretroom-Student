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

**Try an example recording** plays a 24-second excerpt by Alisa Gladyseva. The review covers tone, note accuracy, rhythm and phrasing. Tap a timestamp under
a teacher’s tip to hear the passage. The suggested exercise plan links a listening task,
a short drill and a retake. Tone is a guided listening check. The
audio and reviews are bundled for offline use. To regenerate them from the
excerpt, run `Build/classical-env/bin/python Tools/prepare-android-example.py`.
The build verifies the excerpt against the digest in the prepared reviews.

After **Stop & save**, choose **Review with all teachers**. The public APK measures pluck spacing and timing in the first 30 seconds on the phone. Its four teacher profiles use those measurements to suggest listening points and exercises. For note-by-note melody feedback, try the bundled Spanish Romance example. **View teacher feedback** reopens the selected take’s results offline.

The teacher twins reuse the original app's four simulated profiles:

| Teacher | Priority | Example exercise |
| --- | --- | --- |
| Jun Park | Pitch and clarity | Connect two confirmed melody notes |
| Maya Reyes | Rhythm and groove | Count triplets through two bars |
| Theo Brooks | Touch and phrasing | Shape a two-bar melody phrase |
| Sora Han | Melody by ear | Sing three notes, then find them |

These are fictional, configured teaching profiles, not trained replicas of
real teachers. Their prompts and fallback exercises differ. AI only receives
measured facts, not audio, and cannot diagnose tone, hand position or balance.
Uncertain recordings retain uncertain feedback regardless of teacher.

## Tuner

Tap **Start tuner**, then pluck one open string. Automatic selection or a
fixed target supports standard E2–A2–D3–G3–B3–E4 tuning at A=440 Hz. The
needle shows cents sharp/flat; ±5 cents is labeled in tune. Three consistent
pitch frames are needed before a reading appears. Mute other strings. This is
a monophonic tuner, not chord recognition.

## Privacy and implementation

The public APK keeps recordings and review measurements on the phone. It includes no studio address or API key. An optional self-hosted build supports server-side melody and timing analysis. To build that version, configure your studio, then pass `--with-private-studio` to the build script. That APK embeds the studio address. See the [private studio setup](../ANDROID.md).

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
