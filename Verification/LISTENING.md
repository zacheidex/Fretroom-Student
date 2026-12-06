# Listening review validation

Fretroom sends the first 30 seconds of a take to GPT-Audio 1.5 when the student taps **Listen with AI** in a connected studio. Elapsed time, brightness and changes in the attack envelope come from waveform measurements. Spotify Basic Pitch supplies potential note discrepancies when the student selects the Spanish Romance opening. GPT-Audio receives the waveform and those observations. It chooses a replay focus, a playable exercise and a repetition count. The displayed directions use reviewed teaching language. The two built-in examples store this same model response alongside the SHA-256 of the reviewed recording. New recordings use the live service.

## What changed during testing

We sent the audio model three anonymous WAVs with the same sampled guitar phrase played twice. The second pass had brighter EQ, darker EQ or identical samples. With only audio and the question, GPT-Audio answered “brighter” on all three. In a second trial, free-form coaching invented a problem on the second-to-last note of an unaltered performance. The released path measures the direction of a tonal change, requires a score alignment before flagging pitches and limits the model to exercises supported by the available evidence.

| Recording or control | Released review |
| --- | --- |
| Same phrase twice with a level-matched EQ change | Correctly distinguished brighter, darker and identical on all three original controls. |
| Four additional real guitar recordings, each with +9 dB high-frequency EQ, −9 dB EQ and an unchanged repeat | Correct direction on 11 of 12. One darkened metal passage measured −4.6 dB and was marked uncertain. No reversed direction. |
| Spanish Romance with one G4 changed to G♯4 | Marked G♯4 near 3.9 s, named the expected G4 and assigned the two-note transition. |
| Clean version of the same opening | No specific wrong note flagged. |
| Whole opening raised two semitones | Recognized the transposition and suggested comparing keys without flagging an individual wrong note. |
| Bundled metal study with written rests | Found a 445 ms space near 1.65 s against a typical 150 ms interval. Suggested counting through the space and checking the re-entry. |
| Independent electric guitar take, Ibanez 2820, metal 4 | Marked an attack near 17.3 s. Upper-band energy share fell a median 12.9 dB between attack and tail over 31 usable attacks. Suggested replaying four consecutive pick attacks. |
| Independent live performance of Spanish Romance | Could not confidently align the opening. Withheld note-specific criticism. |
| Silence, broadband noise, a single steady tone and digital overload | Asked for a more usable recording. The local checks make no OpenAI request for these controls. |

The 12 additional comparisons used the first four seconds from the first annotated attack in each recording. We adjusted the high-frequency band, matched RMS, and concatenated the original and modified passages. The unit of analysis is the recorded sound. A change of register or placement of the phone can also change recorded brightness. The experiment does not establish that a player changed hand position. [IDMT-SMT-GUITAR recordings and annotations](https://zenodo.org/records/7544110)

## Independent model assessment

GPT-5.4-mini received 11 anonymized reviews, the known recording conditions and two deliberately mismatched reviews, in shuffled order. It assessed the displayed feedback and practice directions. It did not receive the audio. It judged all 11 final reviews grounded and 10 of 11 actionable. It flagged the unchanged duplicate’s exercise as too generic and rejected both deliberately mismatched reviews. We used earlier rounds on these development examples to improve the app, so these scores are a regression check. The four additional EQ recordings above were evaluated separately against their interventions.

The note comparison covers only the opening **melody** of Spanish Romance. No reference is available for an arbitrary song or metal riff. A timestamp is an invitation to replay the passage. The recording alone cannot establish finger choice, a cause of buzz, or whether a rest or a change of tone was a mistake. The listening tests used recorded files and an Android emulator. They did not measure real phone microphones or learning outcomes with students.

## Run the checks

Use the studio Python environment from the Android setup guide. These controls test gain-matched EQ, a known attack/tail envelope, quiet and clipped audio, noise, a sustained tone and permission to flag pitch errors.

```sh
python Verification/listening.test.py
python Verification/listening-eq.py "$ANNOTATED_GUITAR_DIRECTORY"
node Verification/student-room-review.cjs
node Verification/portable-room.cjs
```

For an opt-in live test, generate the changed-note recording with the classical fixture builder, start a keyed private studio, and run the following in the browser test environment. It imports the recording through the phone-width UI, requests both models, replays the changed note and checks that the review survives reloading.

```sh
node Verification/listening-room.cjs "$STUDIO_URL" Build/Validation/romance-wrong-note.wav
```
