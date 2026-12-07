# Student studio 0.7.0

The public student room runs its coaching on the device. Saving a take triggers measurement of the opening 30 seconds. Switching teachers or updating lesson notes reuses the same measurements. The Spanish Romance example also has a prepared reference melody comparison.

## Attack timing

We chose the review detector using four development recordings, then evaluated it on six different annotated performances from dataset 4 of IDMT-SMT-GUITAR. Three pieces were metal and three classical, played on the Career SG or Ibanez 2820 electric guitar. The figures below use only the six evaluation performances. They cover the first 30 seconds or the complete piece when shorter. Each detection could match one annotated attack within 50 ms. [Dataset and annotations](https://zenodo.org/records/7544110)

| Evaluation recording | Matched | Detected | Annotated |
| --- | ---: | ---: | ---: |
| Career SG, classical 2, 60 BPM | 62 | 78 | 62 |
| Career SG, classical 4, 60 BPM | 84 | 112 | 84 |
| Career SG, metal 5, 180 BPM | 118 | 122 | 127 |
| Ibanez 2820, classical 3, 50 BPM | 60 | 64 | 61 |
| Ibanez 2820, metal 4, 130 BPM | 98 | 99 | 116 |
| Ibanez 2820, metal 6, 130 BPM | 78 | 84 | 95 |
| **Total** | **500** | **559** | **545** |

The native Android recording path and the portable room returned identical counts for each file. Precision was 89.4% and recall was 91.7%. The classical takes produced more extra detections, while the fastest metal passages contained missed attacks. The app labels measurements as estimates and lets the student replay marked passages. Tone, muting technique and fingering require listening or observation. Room acoustics and physical phone microphones were outside this test.

The rendered sixteenth-note exercise has 28 attacks, a nominal 150 ms spacing, and two 450 ms gaps. The saved-take path and live alternate-picking detector found all 28 attacks. The offline review refused to count a pulsed-noise control as guitar and offered input-level guidance for silence.

## Reproduction

Run these commands from the repository root. For the dataset checks, place matching mono PCM16 WAVs and onset CSVs from the dataset into one folder. Give each pair the same filename stem. The optional Android check uses the isolated debug emulator configured in the Android verification guide.

```sh
node Verification/studio-measurements.cjs /path/to/evaluation-pairs
python3 Verification/android-annotated-takes.py /path/to/evaluation-pairs
node Verification/portable-room.cjs
node Verification/student-room-review.cjs
python3 Verification/android_app_test.py
```

The offline browser check covers phone and projector layouts, recording, real audio import, timestamp playback, two independent sets of notes, treatment of invalid files, and exercise updates after reload. Android checks include real PCM capture, automatic feedback, saved takes after restart, silence, both styles and timed replay. An additional manual emulator check imported a text file through the Android system picker. The optional iOS review transport was exercised with a simulated WebKit bridge. Physical iPhone installation requires a signed build from Xcode.

## Portrait

Jun’s card uses Taozhi’s original studio artwork. The [metal teacher portrait](https://github.com/zacheidex/Fretroom-Student/blob/v0.10.0/GuitarTeacherTwin/Assets.xcassets/MetalPortrait.imageset/portrait.jpg) was made with the built-in ImageGen tool using this prompt.

> An editorial photograph for a guitar teacher card. A fictional woman in her 30s with short dark hair in a charcoal shirt, seated in a warm dim rehearsal studio playing a dark solid-body metal electric guitar with a pick. Guitar and teacher occupy the right half, left half naturally shadowed with subtle amp grille texture for white interface text. Horizontal landscape, believable hands mid-riff, warm film grain, muted amber and charcoal, no lettering or logos.
