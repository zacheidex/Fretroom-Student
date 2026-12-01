# Classical practice demo: verification report

Verified locally on December 1, 2026. This is a focused demo for the opening of
Spanish Romance, with accompanied-guitar note estimates, listen-back tools and
optional AI practice advice. It is ready for a private demonstration; a recording
from the owner's physical phone remains the final real-world check.

## What changed

The existing single-note classroom uses a monophonic pitch tracker. Applying
its accuracy score directly to a melody with ringing bass and arpeggios would
be misleading. The added classical view uses a separate polyphonic estimator,
conservative melody alignment and local onset timing. It presents observations
and listening suggestions, without an overall accuracy grade. Native teacher
features and the existing pitch/rhythm scorer were not replaced.

The browser follows the app's existing visual style. On phones, metric rows,
large recording controls, an inline player, slower playback, looping and text
export make the feedback usable without switching repeatedly between screens.

## Audio checks with known answers

Controlled fixtures use overlapping recordings of actual guitar strings from
the existing sample library. Their notes, timing, transposition and inserted
pause are specified before running the detector. They are not human-performance
accuracy benchmarks.

| Input | Known intervention | Measured result |
| --- | --- | --- |
| Steady arpeggio | 84 BPM, 12 melody notes | 84 BPM; 239 ms median pluck spacing; 12 melody notes matched; no flags |
| Changed note | G4 changed to G♯4 at 3.871 s | One possible-note marker at 3.88 s, G4 → G♯4 |
| Transposed arpeggio | Entire take raised 2 semitones | +2 recognized; no wrong-note flags |
| Added pause | 550 ms inserted before the seventh melody note | 788 ms detected gap, 4.36–5.15 s; expected normal gap plus insertion ≈788 ms |
| Quiet version | Real recording amplitude multiplied by 0.12 | Opening still recognized; no wrong-note flags |
| Noisy version | White noise added at approximately 20 dB SNR | Opening still recognized; no wrong-note flags |
| Opposite stereo channels | Left = signal, right = −signal | Opening still recognized; channel selection prevents cancellation |
| Delayed start | Four seconds of silence added | Opening still recognized; no wrong-note flags |
| Silence, white noise, held sine tone | No guitar performance to follow | Uncertain melody/timing; no misleading numerical spacing or note flags; local advice |

The Python suite contains eleven tests, including those variants, duration limits,
a simulated API outage and enforcement of the request cap. All passed. A failing OpenAI request preserves the
measurements and returns a local practice plan.

## Real online performances

1. **Alisa Gladyseva / Alias Guitar**, [Romanza española](https://commons.wikimedia.org/wiki/File:Romanza_espa%C3%B1ola.ogg),
   listed as CC0 1.0. A 24-second excerpt starting at 0.30 s is bundled with
   attribution. The opening was recognized, with 39 matched melody positions,
   a +2-semitone reference shift, approximately 106 BPM and 190 ms typical pluck
   spacing. An independent spectral check of the first melody note found
   approximately 553 Hz, consistent with C♯5 and that transposition. No
   wrong-note marker was raised. Some detected longer gaps remain listening
   prompts, not proven mistakes. The deliberately altered version adds 600 ms
   at excerpt time 8 s; the browser test detects the added gap near that point.
2. **Jim Greeninger**, [Romance Anónimo](https://commons.wikimedia.org/wiki/File:Romance_An%C3%B3nimo_(Jeux_interdits).ogg),
   also listed as CC0 1.0. The first 24-second excerpt after 0.45 s did **not**
   yield sufficiently reliable melody alignment or timing. It is retained as
   an uncertainty check, not represented as a successful recognition. The UI
   withholds tempo, spacing numbers and note criticism for this case. This is
   evidence that the detector does not yet generalize to every recording or
   arrangement of the piece.

The second source's SHA-256 is
`d85885d97a04f6b85eae032b93f20b941470d7356ee869c7a90175b5ea43f3b8`.
Its original and prepared excerpt are in the ignored `Build/Validation` folder.
The first source's hash and excerpt recipe are in
`GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.json`.
The melody reference is attributed to [Jeff Covey's Mutopia edition](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=795)
(CC BY-SA 2.5), with adaptation details in `AudioCredits.txt`.

## Browser and Android checks

- The original five browser tests passed. The original student demo also passed
  its phone-width, real sample analysis, lesson/course reset, language, audio
  upload, result export, installability and offline-cache checks.
- The classical browser flow passed at 320, 360, 390, 412 and 768 px widths:
  real sample analysis, transposition, inserted pause, known changed note,
  WAV and AAC/M4A uploads, slower playback, looping controls, feedback download,
  actual OpenAI coaching and no JavaScript exceptions. Metric text is checked
  for overflow inside its cards, in addition to page overflow.
- An isolated **Android 14 / API 34 emulator**, 720×1600 display, running the
  image's **Chrome 113.0.5672.136**, completed the actual Android file-picker
  flow: select an M4A from Downloads → analyze → recognize the melody at about
  84 BPM → display an AI plan → play at 75% speed.
- The emulator also used private localhost port forwarding. Chrome recognized
  the secure context, exposed the recording button, presented browser and OS
  microphone permissions, recorded WebM audio, decoded it, and submitted it
  successfully. The virtual silent input correctly produced a too-quiet result.
  This verifies the recording flow, **not physical phone microphone quality**.
- Android's font metrics exposed crowded result labels that desktop Chrome did
  not show. Metric cards were changed to stacked rows on small phones.

Local screenshots and detailed machine-readable results are under
`Build/Validation`: `classical-phone-start.png`,
`classical-phone-note-feedback.png`, `android-native-feedback.png`,
`android-recording-feedback.png`, `classical-test-results.json`, and
`android-validation.json`. These artifacts are intentionally not published.

## A short demonstration

1. Open the private classical link on a phone and tap **Example performance**.
   Explain that the observations come from the audio, and the AI writes a
   practice plan from those measurements.
2. Try **Example with a pause**. Replay and loop the highlighted gap. Show how
   75% playback makes the transition easier to hear. The pause is explicitly
   labeled as an artificial demonstration.
3. Upload a 15–30 second take of the opening from the phone's recorder. Choose
   one suggested moment, listen to confirm it, and follow the practice plan.
4. Save the feedback. If the recording is uncertain, demonstrate the honest
   retry guidance rather than presenting it as a performance judgment.

## Limits and operating notes

This is not a validated musical assessment system. Two real recordings and
controlled fixtures cannot establish general note accuracy. Ringing voices,
quiet melody, recording placement, expressive timing and arrangement changes
can defeat detection. The demo does not assess tone, buzzing, fingering, hand
position or the full score. AI wording can vary and cannot recover information
the local measurements did not establish.

The private computer must stay awake and on the same network. LAN HTTP supports
uploads; live microphone access uses USB localhost forwarding. Classical
analysis needs the Python server and is not an offline feature. The key is
server-side, audio is temporary, and only summaries are sent to OpenAI. Local
advice covers API outages. The estimated AI guard is $2 and 100 requests;
validation used only a few cents. See [ANDROID.md](../ANDROID.md) for setup,
service control, privacy details and reproduction commands.

The final privacy checks passed: key-file permissions are 0600; the key was not
found in source or browser assets; repository/key/traversal paths return 404;
foreign-origin analysis requests return 403. Both private Wi-Fi and localhost
health checks were ready. The user service remains enabled and running.
