# Listening review validation

## Current studio (0.9.1)

A local studio can use Spotify Basic Pitch for polyphonic note transcription and Qwen3-14B through Ollama for the exercise. Qwen receives the aligned notes, timing or tone observations as text. It selects a supported exercise and adapts it to the take. The direct-audio alternative uses GPT-Realtime-2.1. A prepared example names the model that originally reviewed it.

**Real performance check.** We shifted three short regions of Alisa Gladyseva’s recorded *Spanish Romance*, one semitone each, and compared the edited takes with the untouched performance. The edits move everything sounding in the region, including accompaniment. The performance is two semitones above the reference score. The app compared each edit in the performer’s key. [Original CC0 performance](https://commons.wikimedia.org/wiki/File:Romanza_espa%C3%B1ola.ogg)

| Recording | Score location | Displayed result |
| --- | --- | --- |
| Original performance | — | Opening recognized, no wrong-note flag |
| Region raised at 2.72 s | Measure 2, beat 2 | C5 heard, B4 expected, replay at 2.74 s |
| Region lowered at 4.43 s | Measure 3, beat 2 | G4 heard, G♯4 expected, replay at 4.46 s |
| Region raised at 6.06 s | Measure 4, beat 2 | Missed the edit |

In the five controlled sample-based takes below, all five flags identified the right measure, beat and pitches. In the recorded performance, two of three edited regions were flagged and neither clean control received a pitch accusation. A one-semitone discrepancy is also explained as one fret higher or lower. The reference button plays the target in the performer’s key.

## Direct cloud listening (0.9.0 and later)

The full GPT-Realtime-2.1 model hears the first 30 seconds of new recordings and imports automatically in a connected studio. Spotify Basic Pitch aligns detected pitches to the Spanish Romance opening. The score has three melody beats per measure. Timing may vary with the player, so measure and beat come from the aligned note’s score index. A separate waveform check finds unusually noisy attacks compared with surrounding plucks. The model chooses which measured tone feature it hears and writes one practice instruction. For an unusable take it can ask for a clearer recording. [Published score](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=795)

### Model selection

We sent the same eight audio controls to three models on the project's OpenAI account. All received 24 kHz mono audio and the same task descriptions without intervention labels or filenames. Pitch questions included the written melody without the measured alignment. Tone questions supplied neither the direction of the change nor waveform measurements. We counted an unambiguous final answer even if it had a preamble. An abstention or a request to provide audio received no credit.

| Isolated listening task | GPT-Audio-1.5 | GPT-Realtime-2.1 mini | GPT-Realtime-2.1 |
| --- | ---: | ---: | ---: |
| Brighter, darker, identical repeat | 0/3 | 0/3 | 2/3 |
| Clean melody, changed note, transposed melody | 1/3 | 0/3 | 2/3 |
| Scratchy attack and corresponding clean control | 0/2 | 1/2 | 1/2 |
| **Total** | **1/8** | **1/8** | **5/8** |

These are eight single trials on controlled excerpts, not a general model ranking. The full model missed the isolated wrong note and abstained on the scratch without supporting evidence. The production path couples it with score alignment and acoustic evidence. OpenAI lists the older `gpt-audio` alias for shutdown on January 20, 2027, and recommends `gpt-audio-1.5` as the replacement. The practical reason for choosing Realtime 2.1 was its performance on the same guitar audio. [Deprecations](https://developers.openai.com/api/docs/deprecations) · [Realtime 2.1 model](https://developers.openai.com/api/docs/models/gpt-realtime-2.1)

### What the student hears

In the worked example the teacher flags **measure 2, beat 3** at **3.9 seconds**. It hears G♯4 where the score calls for G4. **Replay** starts just before the transition; **Hear G4** plays the target pitch. Four additional rendered takes moved the error to other beats, varied tempo and changed the amount of silence before playing. The alignment located all four changes at the right measure and beat, within 0.02 seconds of the placed event. The clean take had no pitch flag. A separate take with a planted scratch produced a replay marker at 3.9 seconds and a lighter-touch exercise. These are controlled recordings.

## Earlier release (0.8.0)

The following results describe the previous GPT-Audio-1.5 implementation, which the student triggered manually.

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
python Verification/listening-performance.py
python Verification/listening-eq.py "$ANNOTATED_GUITAR_DIRECTORY"
node Verification/student-room-review.cjs
node Verification/portable-room.cjs
```

For an opt-in live test, generate the changed-note recording with the classical fixture builder, start a keyed private studio, and run the following in the browser test environment. It imports the recording through the phone-width UI, waits for automatic review, replays the changed note and checks that the review survives reloading.

```sh
node Verification/listening-room.cjs "$STUDIO_URL" Build/Validation/romance-wrong-note.wav
```
