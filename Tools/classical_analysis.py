"""Measurements for a short, accompanied classical-guitar take.

The polyphonic note estimates are uncertain observations, never a performance grade.
The reference is the opening minor section of the traditional Spanish Romance.
"""
from contextlib import redirect_stdout
import io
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


def performance_beats(events, shift, anchor, beat):
    """Follow exact melody pitches with a moving beat for measuring tempo changes.

    Score slips and substitutions can interrupt a run. They never become new pitch flags.
    """
    paths = [(0., anchor, beat, [(0,anchor)])]
    for index, target in enumerate(ROMANCE[1:]+shift,1):
        best = {}
        for cost, last, pulse, pairs in paths:
            missed = index-pairs[-1][0]
            if missed<=3:
                best_key = (last, round(pulse,2))
                proposal = (cost+1.35,last,pulse,pairs)
                if best_key not in best or best[best_key][0]>proposal[0]:
                    best[best_key] = proposal
            for event in events:
                dt = (event["time"]-last)/missed
                if dt > pulse*1.65:
                    break
                if dt < pulse*.55 or event["midi"]!=target:
                    continue
                time = event["time"]
                penalty = 2*abs(np.log(dt/pulse)) + .2*(1-event["strength"])
                paced = .55*pulse+.45*dt
                key = (time,round(paced,2))
                proposal = (cost+penalty,time,paced,pairs+[(index,time)])
                if key not in best or best[key][0]>proposal[0]:
                    best[key] = proposal
        if not best:
            break
        paths = sorted(best.values(),key=lambda p:p[0])[:24]
    pairs=min(paths,key=lambda p:p[0])[3]
    return [{"beat":i,"time":round(t,3)} for i,t in pairs]


def match_opening(events, bpm, duration):
    """Conservative alignment with key/tempo search; extra accompaniment is not penalized as mistakes."""
    if len(events) < 8 or bpm is None:
        return {"status": "uncertain", "reason": "Not enough clear melody notes to follow the opening."}
    candidates = []
    # Re-estimate the whole excerpt's pulse; do not score expressive timing against a metronome.
    for shift in range(-5, 6):
        first = [event for event in events if event["midi"] == ROMANCE[0]+shift and event["time"] < 8]
        if not first:
            continue
        origin = first[0]["time"]
        for tempo in np.linspace(bpm*.82, bpm*1.18, 13):
            beat = 60/tempo
            count = min(len(ROMANCE), max(0, int((duration-origin-.15)/beat)+1))
            if count < 8:
                continue
            selected = [event for event in events if event["time"] <= origin+(count-.25)*beat]
            n, m = count, len(selected)
            cost = np.zeros((n+1,m+1))
            step = np.zeros((n+1,m+1),dtype=np.uint8)
            cost[:,0] = np.arange(n+1)*.9
            step[1:,0] = 1
            cost[0,:] = np.arange(m+1)*.08
            step[0,1:] = 2
            for i in range(1,n+1):
                target = ROMANCE[i-1]+shift
                for j in range(1,m+1):
                    event = selected[j-1]
                    distance = abs(event["midi"]-target)
                    timing = abs(event["time"]-origin-(i-1)*beat)/beat
                    pair = cost[i-1,j-1]+min(1.6,distance*.7)+min(1.8,timing*.4)
                    options = (pair,cost[i-1,j]+.9,cost[i,j-1]+.08)
                    choice = int(np.argmin(options))
                    cost[i,j],step[i,j] = options[choice],choice
            pairs=[]
            i,j=n,m
            while i or j:
                action=step[i,j]
                if action==0:
                    i-=1;j-=1;pairs.append((i,selected[j]))
                elif action==1:
                    i-=1
                else:
                    j-=1
            pairs.reverse()
            exact=sum(event["midi"]==ROMANCE[index]+shift for index,event in pairs)
            candidates.append((cost[n,m]/n,exact/n,shift,float(tempo),pairs,n,beat))
    if not candidates:
        return {"status":"uncertain","reason":"The recording may start later in the piece, or the melody is not clear enough."}
    best=min(candidates,key=lambda candidate:candidate[0])
    _,coverage,shift,tempo,pairs,count,beat=best
    if coverage < .65 or len(pairs)<8:
        return {"status":"uncertain","reason":"I could not reliably follow the opening melody over the accompaniment."}
    matched={index:event for index,event in pairs if event["midi"]==ROMANCE[index]+shift}
    spots=[]
    for index,event in pairs:
        target=int(ROMANCE[index])+shift
        if event["midi"]==target or event["strength"]<.55 or index-1 not in matched or index+1 not in matched:
            continue
        if any(other["midi"]==target and abs(other["time"]-event["time"])<beat*.5 for other in events):
            continue
        # The opening has one melody note per quarter-note beat in 3/4.
        spots.append({"time":round(event["time"],2),"measure":1+index//3,"beat":1+index%3,
                      "previous":note_name(int(ROMANCE[index-1])+shift),"expected":note_name(target),
                      "detected":note_name(event["midi"]),"label":"Possible note to check"})
    pulse_notes = performance_beats(events,shift,matched[0]["time"],beat) if 0 in matched else []
    return {"status":"recognized","pulse_notes":pulse_notes,"transposition_semitones":shift,"matched_notes":len(matched),
            "reference_notes":count,"estimated_bpm":round(tempo),"check_spots":spots[:3],
            "notes":[{"time":round(event["time"],2),"name":note_name(event["midi"]),
                      "matches_reference":event["midi"]==int(ROMANCE[index])+shift} for index,event in pairs]}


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
