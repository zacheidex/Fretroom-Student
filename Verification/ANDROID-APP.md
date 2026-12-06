[Student studio 0.7.0 verification and recording benchmark](STUDENT-STUDIO.md)

# Android verification — 0.4.0

On the Android 14 emulator, a new microphone take was saved and reviewed through
the private server. The review reopened after a force-stop in airplane mode.
All four bundled teacher examples displayed different observations and played
their marked passages offline. Existing WebView reviews opened after upgrade,
and a temporary guide could be retried explicitly. The signed release installed
over 0.3.1, and the Record screen opened the included example. The private
download matched the signed APK. Physical guitar capture was not retested.

## Previous verification — 0.3.1

Verified December 1, 2026. Package `com.fretroom.practice`, minimum Android 8,
target API 35. The original 0.2.0 behavior counted example-audio attacks and
animated a finger guide on a timer. Version 0.3.1 removes both from performance
feedback: examples play without a detector or microphone; live practice is
silent and its indicator responds only to actual detector events.

## Pluck detection

All 22 controlled cases pass. The 16 overlapping recorded-string cases contain
1,024 known plucks, of which 1,021 are detected: 98.44–100% per-case recall and
100% precision using one-to-one pairing within ±80 ms. Quiet, noisy and
22.05 kHz cases each miss one initial attack. This is a constructed fixture
benchmark, not general accuracy on phone recordings.

The six negative cases produce zero detections: silence, stationary noise,
a held tone, rising noise, pulsed noise, and a rising hum with hiss. Rising
noise and hum triggered the previous detector. The revised detector gates
spectral flatness, calibrates over the full quiet period, and uses a fixed
75 ms refractory interval. Replaying the same audio at targets 30, 60, 90 and
120 BPM produces identical detections; the target no longer affects counting.

| Input | Result |
| --- | --- |
| PIMA, 60 BPM | 60.48 BPM; 2 ms recent spacing variation |
| Tremolo, 80 BPM | 81.52 BPM; 3.3 ms variation |
| Intentionally uneven PIMA | 59.52 BPM; 54 ms variation |
| Noise/hum/silence controls | Zero plucks |

Median detector delay is 34 ms; the 95th percentile is 40 ms. This excludes
physical microphone, Android buffering and display latency. The stricter noise
gate can miss quiet or noisy attacks; its tradeoff needs physical-phone testing.

## Tuner

All 62 cases pass: six known pitches with −25/0/+25-cent offsets at 16, 44.1 and
48 kHz, six real guitar-string recordings, silence and noise. Harmonic test
signals deliberately have a stronger second harmonic. The largest synthetic
90th-percentile absolute error is below 0.75 cents. Real-string readings are
within the 35-cent test tolerance of their named notes; those recordings are
not a precision tuning standard. Silence and white noise yield no pitch.

The shipped Java YIN code runs in these tests. Separate UI checks confirm the
flat/sharp direction and silence state. A phone microphone's real tuning
accuracy and input latency remain untested.

## Android flows

The installed debug APK runs on an isolated Android 14 emulator, including its
native AudioRecord, AudioTrack, MediaPlayer and local WebView paths.

- Example playback emits no performance frames and shows no pluck count.
- A silent microphone produces zero plucks; example playback is disabled during capture.
- Record, stop and finalize produce valid mono PCM16 WAV files.
- Native playback and 75% playback work. Completed playback resets for replay.
- Backgrounding saves the take and releases the microphone.
- Takes persist after force-stop/relaunch; interrupted WAV headers are repaired.
- Rapid record/stop returns to a usable recorder.
- Save to Files produces a byte-identical exported WAV; Share opens Android's chooser.
- The recording content provider rejects callers without a URI grant.
- First-run microphone permission grant starts capture.
- The three screens fit the phone viewport.

## Song review and teacher twins

All 11 existing classical-audio tests and three teacher-profile tests pass.
The latter verify distinct exercises, unchanged facts, no fabricated diagnosis
for silence, and different profile instructions around identical API evidence.
The five original browser regression tests also pass.

A real CC0 Spanish Romance excerpt was uploaded from the Android app to the
private server and reviewed with the actual API. Maya's advice focused on
triplet counting and transitions; Theo's focused on intentional phrase
breathing. Their returned measurement objects are identical. Results are saved
separately per take/teacher. The four profiles are fictional configurations
from the original app, not learned replicas of real teachers.

## Reproduction and artifacts

See [build and test commands](../Android/README.md).

- `Build/PulseValidation/verified-results.json`
- `Build/TunerValidation/results.json`
- `Build/AndroidApp/android-app-results.json`
- `Build/AndroidApp/export-checks.json`
- `Build/AndroidApp/lifecycle-checks.json`
- `Build/AndroidApp/teacher-review-results.json`
- `Build/AndroidApp/release/apk-info.json`

The release uses the existing signing certificate and disables debugging.
The APK contains no OpenAI credential. Practice, recording and tuning remain
local; a requested review uploads only the opening to the private computer.
The AI request contains measurements, not the audio.

## Remaining check

No physical Android phone is connected. The user's reported example-counting
problem is reproduced in the old design and removed from the new pipeline.
Real guitar capture on that phone still needs a short test in the actual room;
synthetic fixtures and emulator silence cannot establish field accuracy.
