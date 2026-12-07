"""Measurements for a short, accompanied classical-guitar take.

The polyphonic note estimates are uncertain observations, never a performance grade.
The reference is the opening minor section of the traditional Spanish Romance.
"""
from contextlib import redirect_stdout
import io
import math
from pathlib import Path
import threading
import tempfile

import librosa
import numpy as np
import soundfile as sf

# Sounding pitches, standard tuning. Reference: Mutopia edition, Jeff Covey,
# https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=795 (CC BY-SA 2.5).
ROMANCE = np.array([
    71,71,71, 71,69,67, 67,66,64, 64,67,71,
    76,76,76, 76,74,72, 72,71,69, 69,71,72,
    71,72,71, 75,72,71, 71,69,67, 67,66,64,
    66,66,66, 66,67,66, 64,64,64, 64,
], dtype=int)
_model = None
_model_lock = threading.Lock()


def note_name(midi):
    names = ("C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B")
    return names[int(midi) % 12] + str(int(midi) // 12 - 1)


def melody_events(path):
    global _model
    import basic_pitch
    from basic_pitch.inference import Model, predict
    with _model_lock:
        if _model is None:
            _model = Model(next(Path(basic_pitch.__file__).parent.rglob("*.onnx")))
        with redirect_stdout(io.StringIO()):
            _, _, events = predict(path, _model, minimum_frequency=260, maximum_frequency=1100,
                                   onset_threshold=.5, frame_threshold=.3, minimum_note_length=90)
    return sorted([{"time": float(start), "end": float(end), "midi": int(pitch), "strength": float(strength)}
                   for start, end, pitch, strength, _ in events
                   if strength >= .45 and end-start >= .17], key=lambda event: event["time"])


def score_anchors(events, bpm):
    """Trace locally paced runs of matching pitches, allowing steps over unplayed or unclear beats."""
    times = [e["time"] for e in events]
    pitches = np.array([e["midi"] for e in events])
    solutions = []
    for shift in range(-5,6):
        rows = []
        paths = []
        for index,target in enumerate(ROMANCE+shift):
            row = {}
            for j in np.flatnonzero(pitches==target):
                t = times[j]
                # Start partway through the score when the recording starts mid-phrase.
                best = (1.,None,None)
                for step in range(1,min(index,4)+1):
                    for prev,(value,old_beat,_) in rows[index-step].items():
                        gap = (t-times[prev])/step
                        if not .26<=gap<=1.55:
                            continue
                        if old_beat:
                            change = abs(math.log(gap/old_beat))
                            if change>.58:continue
                        else:
                            change = .25*abs(math.log(gap/(60/bpm))) if bpm else 0.
                        score = value+1.45-.49*(step-1)-1.7*change
                        if score>best[0]:
                            pulse = .55*old_beat+.45*gap if old_beat else gap
                            best = (score,pulse,(index-step,prev))
                row[j] = best
                paths.append((best[0],index,j))
            rows.append(row)
        # Compare different placements, ignoring alternate tails of the same path.
        for value,i,j in sorted(paths,reverse=True)[:12]:
            pairs = []
            while True:
                pairs.append((i,events[j]))
                parent=rows[i][j][2]
                if parent is None:break
                i,j=parent
            pairs.reverse()
            span=pairs[-1][0]-pairs[0][0]+1
            coverage = len(pairs)/span
            if len(pairs)<8 or coverage<(.80 if len(pairs)<12 else .65) or len({e["midi"] for _,e in pairs})<3:
                continue
            # A chance subsequence in unrelated music may skip many loud top-line notes.
            first,last=pairs[0][1]["time"],pairs[-1][1]["time"]
            if len(pairs)<13 and (last-first)<.60*(times[-1]-times[0]):
                continue
            treble=[e for e in events if first-.05<=e["time"]<=last+.05 and
                    e["midi"]>=int(ROMANCE.min()+shift)-1 and e["strength"]>=.52]
            covered=sum(any(abs(e["time"]-a["time"])<.16 for _,a in pairs) for e in treble)
            if treble and covered/len(treble)<.48:
                continue
            score=value+.12*len(pairs)-.04*pairs[0][0]
            solutions.append((score,shift,pairs))
            break
    if not solutions:
        return None
    solutions.sort(key=lambda s:-s[0])
    if len(solutions)>1 and solutions[0][0]-solutions[1][0]<1.8:
        return None
    _,shift,pairs=solutions[0]
    return shift,pairs


def between_anchors(events, pairs, shift):
    """Identify substitutions inside timed, pitch-supported boundaries. Silence alone cannot prove an omission."""
    spots,unclear=[],[]
    periods=np.diff([e["time"] for _,e in pairs])/np.diff([i for i,_ in pairs])
    for k,((left,a),(right,b)) in enumerate(zip(pairs,pairs[1:])):
        step=right-left
        if step==1:continue
        beat=periods[k]
        neighbors=[p for j,p in enumerate(periods) if 0<abs(j-k)<=3]
        if not neighbors or abs(math.log(beat/np.median(neighbors)))>.30:continue
        for i in range(left+1,right):
            t=a["time"]+(i-left)*beat
            target=int(ROMANCE[i])+shift
            window=min(.19,.31*beat)
            nearby=[e for e in events if abs(e["time"]-t)<=window]
            if any(e["midi"]==target and e["end"]>=t+.06 and e["time"]<=t+window
                   and e["time"]>=t-.52*beat for e in events):
                continue
            viable=[e for e in nearby if e["strength"]>=.49 and e["end"]-e["time"]>=min(.20,.35*beat)
                    and abs(e["midi"]-target)<=7 and e["midi"]!=target]
            where={"time":round(t,2),"measure":1+i//3,"beat":1+i%3,"expected":note_name(target),
                   "previous":note_name(int(ROMANCE[i-1])+shift)}
            if viable:
                viable.sort(key=lambda e:(abs(e["time"]-t)/beat-.35*e["strength"]))
                heard=viable[0]
                # Multiple distinct simultaneous candidates make the treble voice ambiguous.
                if not any(e["midi"]!=heard["midi"] and e["strength"]>=heard["strength"]-.03 for e in viable[1:]):
                    spots.append({**where,"time":round(heard["time"],2),"detected":note_name(heard["midi"]),
                                  "label":"Melody note to check"})
                    continue
            unclear.append({**where,"label":"Melody note unclear"})
    return spots,unclear


def match_opening(events, bpm, duration):
    placement=score_anchors(events,bpm) if len(events)>=7 else None
    if not placement:
        return {"status":"uncertain","reason":"I couldn’t follow enough consecutive melody pitches to locate this passage in the minor section."}
    shift,pairs=placement
    spots,unclear=between_anchors(events,pairs,shift)
    periods=np.diff([e["time"] for _,e in pairs])/np.diff([i for i,_ in pairs])
    notes=[{"time":round(e["time"],2),"name":note_name(e["midi"]),"matches_reference":True} for _,e in pairs]
    notes.extend({"time":s["time"],"name":s["detected"],"matches_reference":False} for s in spots)
    start,end=pairs[0][0],pairs[-1][0]
    return {"status":"recognized","transposition_semitones":shift,"matched_notes":len(pairs),"reference_notes":end-start+1,
            "estimated_bpm":round(60/np.median(periods)),"check_spots":spots,"unclear_notes":unclear,
            "first_measure":1+start//3,"last_measure":1+end//3,"first_time":round(pairs[0][1]["time"],2),
            "last_time":round(pairs[-1][1]["time"],2),"notes":sorted(notes,key=lambda n:n["time"]),
            "pulse_notes":[{"beat":i,"time":round(e["time"],3)} for i,e in pairs]}


def analyze_file(path, *, include_melody=True):
    info=sf.info(path)
    if not 8000 <= info.samplerate <= 96000 or not 1 <= info.channels <= 2 or not 2 <= info.duration <= 60.1:
        raise ValueError("Choose a mono or stereo recording between 2 and 60 seconds.")
    signal,rate=sf.read(path,always_2d=True,dtype="float32")
    if not 8000 <= rate <= 96000 or not 2 <= len(signal)/rate <= 60.1:
        raise ValueError("Choose a recording between 2 and 60 seconds.")
    if not np.isfinite(signal).all():
        raise ValueError("The recording contains invalid audio samples.")
    # Prefer the stronger channel; averaging an out-of-phase stereo recording can cancel the guitar.
    signal=signal[:,int(np.argmax(np.mean(signal**2,axis=0)))]
    duration=len(signal)/rate
    peak=float(np.max(np.abs(signal)))
    rms=float(np.sqrt(np.mean(signal**2)))
    recording={"peak_dbfs":round(20*np.log10(max(peak,1e-9)),1),
               "rms_dbfs":round(20*np.log10(max(rms,1e-9)),1),
               "clipped_percent":round(float(np.mean(np.abs(signal)>=.999))*100,3)}
    if rms<.0006:
        return {"duration":round(duration,2),"recording":recording,"status":"too_quiet",
                "timing":None,"melody":{"status":"uncertain"},"moments":[],
                "summary":"The recording is too quiet to measure reliably. Move the phone closer and try again."}
    y=librosa.resample(signal,orig_sr=rate,target_sr=22050) if rate!=22050 else signal
    hop=220
    envelope=librosa.onset.onset_strength(y=y,sr=22050,hop_length=hop,n_fft=1024)
    onsets=librosa.onset.onset_detect(onset_envelope=envelope,sr=22050,hop_length=hop,units="time")
    intervals=np.diff(onsets)
    typical=float(np.median(intervals)) if len(intervals) else None
    variation=float(np.median(np.abs(intervals-typical))/typical) if typical else None
    bpm=20/typical if typical and .10<=typical<=.6 and len(onsets)>=12 and variation<.30 else None
    moments=[]
    # Do not turn an unstable onset stream (noise, ornaments, missed plucks) into
    # precise-looking spacing feedback. The raw event times remain diagnostic.
    if bpm:
        for index,gap in enumerate(intervals):
            if gap>max(typical*1.7,.35) and onsets[index]>.6 and onsets[index+1]<duration-.6:
                moments.append({"time":round(float(onsets[index]),2),"end":round(float(onsets[index+1]),2),
                                "label":"Longer space between plucks","gap_ms":round(float(gap)*1000),
                                "detail":"Listen back: this may be a pause, rubato, or a pluck the detector missed."})
    moments=sorted(moments,key=lambda item:item["gap_ms"],reverse=True)[:3]
    timing={"status":"estimated" if bpm else "uncertain",
            "onset_count":len(onsets),"typical_gap_ms":round(typical*1000) if bpm else None,
            "spacing_variation_percent":round(variation*100) if bpm else None,
            "estimated_bpm":round(bpm) if bpm else None,
            "onsets":[round(float(value),3) for value in onsets]}
    if include_melody:
        # The model must receive the same selected channel, not its own stereo average.
        with tempfile.TemporaryDirectory(prefix="fretroom-melody-") as directory:
            mono=Path(directory)/"mono.wav"
            sf.write(mono,y,22050,subtype="FLOAT")
            melody=match_opening(melody_events(mono),bpm,duration)
    else:
        melody={"status":"not_requested"}
    if melody.get("status")=="recognized":
        for spot in melody["check_spots"]:
            moments.insert(0,{**spot,"end":round(min(duration,spot["time"]+1.5),2),
                              "detail":f"The estimate heard {spot['detected']} where the opening suggests {spot['expected']}. Check by listening."})
    # Downsample for a compact, truthful waveform visualization; no raw audio goes to the text model.
    blocks=np.array_split(np.abs(y),min(240,len(y)))
    waveform=[round(float(np.max(block))/max(peak,1e-9),3) for block in blocks]
    summary="The opening melody is recognizable. Listen to the highlighted moments, then repeat a short phrase."
    if melody.get("status")!="recognized":
        summary="Use the timing overview and listen-back markers to choose one short phrase to practice."
    if not bpm and melody.get("status")!="recognized":
        summary="The melody and pluck spacing are uncertain. Listen back, then try a closer recording of the opening."
    if len(onsets)<8:
        summary="Too few clear plucks were detected for reliable timing feedback. Try a closer, quieter recording."
    return {"status":"analyzed","duration":round(duration,2),"recording":recording,"timing":timing,
            "melody":melody,"moments":moments[:4],"waveform":waveform,"summary":summary,
            "scope":"Estimates for the opening of Spanish Romance; accompaniment, rubato and missed detections can affect them. This is not a performance grade."}
