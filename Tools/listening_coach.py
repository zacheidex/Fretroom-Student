"""Audio coaching for the private studio. Analyze the opening or a complete take for the classical teacher."""
import base64
import io
import json
import math
import os
import re
import tempfile
import time
import wave
from pathlib import Path
from urllib.request import Request, urlopen

import numpy as np
from scipy.signal import butter, find_peaks, hilbert, resample_poly, sosfilt
import soundfile as sf

MODEL = "gpt-realtime-2.1"
RESERVATION_USD = .045
MODES = {"listen-classical", "listen-classical-romance"}
FULL_MODES = {mode+"-full" for mode in MODES}
BUILD = Path(__file__).resolve().parents[1] / "Build"
LIBRARY = json.loads((BUILD.parent / "StudentRoom" / "teacher-library.json").read_text())
TEACHER_VOICE = {
    "classical": "You are Jun Park, the simulated classical guitar teacher. Teach by singing a phrase, isolating a change, and putting it back into the music. Listen for melody over bass and continuity between plucks.",
}
TONE = {
    "brighter": "The notes sound brighter in the second half.",
    "darker": "The notes sound darker in the second half.",
    "similar": "The beginning and end sound about equally bright.",
    "uncertain": "The change in tone is too subtle for me to judge confidently.",
}

# The audio model chooses only from playable interventions. It cannot turn a missed
# detector event or a whole-phrase transposition into a new pitch accusation.
DRILLS = {
    "steady_pulse": ("Compare the pulse at the beginning and end of the marked passage.",
                     "Play the passage with a click {reps} times. Aim for the same spacing at the end as at the start."),
    "clear_sustain": ("Replay the marked note and listen for a rattle while it rings.",
                      "Pluck the marked note gently {reps} times and listen to the ringing part after each attack."),
    "change_key": (
        "Sing the opening three melody notes with playback. Listen for their shape as you move the same phrase between keys.",
        "Play the first three melody notes in the recorded key, then in the reference key. Repeat {reps} times. Listen for the same intervals in both versions."),
    "repeat_control": (
        "Replay the opening once and hum the melody through the accompaniment.",
        "Repeat the opening {reps} times at the same tempo. Listen back to two passes and check whether you can hum the same melody over both."),
    "pitch_transition": (
        "Replay the flagged transition. Sing the expected melody note, then listen for the pitch the guitar lands on.",
        "Play the note before the marker and the target note alone {reps} times. Add the bass on the last pass. Listen for the same landing pitch with and without the bass."),
    "match_colour": (
        "Compare the beginning and end. Can you hear the same amount of edge at the front of the notes?",
        "Record the same short phrase twice, keeping tempo and phone position fixed. Repeat {reps} times. Aim for the same amount of edge in both passes."),
    "contrast_colour": (
        "Replay a note in each half. Listen for the balance between the bright edge and the body of the sound.",
        "Play one short phrase near the fingerboard, then nearer the bridge, at the same volume. Repeat {reps} times. On playback, identify which pass sounds brighter with your eyes closed."),
    "voice_melody": (
        "Hum the top line through the bass entries. Can you keep following it without turning the volume up?",
        "Play two beats of melody alone, then add the bass. Repeat {reps} times, keeping the top line just as easy to sing in the full version."),
    "join_notes": (
        "Listen to the end of one melody note and the start of the next. Where do they join or leave space?",
        "Play one bar of the melody slowly {reps} times. On the last two passes, listen for the same connection between each pair of notes."),
    "even_edge": (
        "Replay a short group of attacks at the same listening volume. Which has the most edge?",
        "Repeat the same four notes {reps} times, keeping the recording position fixed. Listen for one attack that sticks out, then repeat the group at an even level."),
}


def coaching_choices(facts, style):
    if facts["spots"]:
        return ["pitch_transition"]
    if facts.get("tempo_change") or facts.get("timing_spots"):
        return ["steady_pulse"]
    if facts.get("buzz"):
        return ["clear_sustain"]
    if facts.get("shift_semitones"):
        return ["change_key"]
    if facts.get("scratch"):
        return ["even_edge"]
    if facts.get("reference_recognized"):
        return ["repeat_control","voice_melody"]
    if facts["direction"] in ("brighter","darker"):
        return ["match_colour","contrast_colour"]
    return ["voice_melody","join_notes","even_edge","match_colour"]


class StudioUnavailable(Exception):
    pass


def opening(path, start=0, seconds=30):
    with sf.SoundFile(path) as f:
        if f.format not in ("WAV", "WAVEX") or not 8000 <= f.samplerate <= 96000 or not 1 <= f.channels <= 2:
            raise ValueError("Choose a mono or stereo WAV recording.")
        if len(f) < 2*f.samplerate:
            raise ValueError("Record at least two seconds of playing.")
        rate = f.samplerate
        f.seek(round(start*rate))
        channels = f.read(round(seconds*rate), always_2d=True, dtype="float32")
    if not np.isfinite(channels).all():
        raise ValueError("This recording contains invalid samples.")
    x = channels[:, np.argmax(np.mean(channels**2, axis=0))]
    factor = math.gcd(rate, 24000)
    y = resample_poly(x, 24000//factor, rate//factor) if rate != 24000 else x
    return x, y, rate


def spectrum(segment):
    # Equal analysis windows in each half. Exclude silent windows from each estimate.
    frames = np.lib.stride_tricks.sliding_window_view(segment, 1024)[::512]
    levels = np.mean(frames**2, axis=1)
    active = frames[levels > max(2.5e-7, np.quantile(levels, .95)*.02)]
    if len(active) < 6:
        return None, None
    power = np.abs(np.fft.rfft(active*np.hanning(1024), axis=1))**2
    hz = np.fft.rfftfreq(1024, 1/24000)
    band = power[:, (hz >= 100) & (hz < 4800)]
    hi = power[:, (hz >= 1600) & (hz < 4800)].sum(axis=1)
    share = np.median(10*np.log10(np.maximum(1e-12, hi/band.sum(axis=1).clip(1e-12))))
    flatness = np.exp(np.mean(np.log(band.clip(1e-12)), axis=1))/np.mean(band, axis=1).clip(1e-12)
    return float(share), float(np.median(flatness))


def tempo_change(times, score_beats=None):
    """Compare two sustained runs of the same rhythmic unit. Ignore isolated gaps."""
    times = np.asarray(times, dtype=float)
    intervals = np.diff(times)
    if score_beats is not None:
        steps = np.diff(score_beats)
        intervals = np.divide(intervals, steps, out=np.full_like(intervals, np.nan), where=(steps > 0) & (steps <= 2))
    if len(intervals) < 10:
        return None
    # Sliding medians can also catch a change that starts late in the opening.
    width = min(8, max(4, len(intervals)//4))
    def typical(group):
        usable = group[(group >= .075) & (group <= 2)]
        if len(usable) < .75*len(group):
            return None
        center = np.median(usable)
        if np.mean(abs(usable/center-1) < .16) < .75:
            return None
        return float(center)
    early = typical(intervals[:width])
    late = typical(intervals[-width:])
    if not early or not late:
        return None
    ratio = early / late
    min_ratio,max_ratio = (.45,2.25) if score_beats is not None else (.64,1.65)
    if not (1.12 <= ratio <= max_ratio or min_ratio <= ratio <= .89):
        return None
    # Without a score, half/double time or a switch between common subdivisions
    # can look like acceleration. Require a gradual progression through a middle pace.
    windows = [(i, typical(intervals[i:i+width])) for i in range(len(intervals)-width+1)]
    valid = [(i,v) for i,v in windows if v is not None]
    if len(valid) < .7*len(windows):
        return None
    progresses = [(i,(v-early)/(late-early)) for i,v in valid]
    if score_beats is None:
        if not any(.23 < fraction < .77 for _,fraction in progresses):
            return None
        # An abrupt change of subdivision can produce a single blended median.
        middle = [i for i,f in progresses if .18 < f < .82]
        if len(middle) < max(2, width//2):
            return None
    marker = next((i for i,f in progresses if f >= .5), len(intervals)-width)
    if any(f < .15 for i,f in progresses if i > marker+width):
        return None
    index = min(marker+width//2,len(times)-1)
    result = {"time":round(float(times[index]),2),"change_percent":round((ratio-1)*100),
              "early_ms":round(1000*early),"late_ms":round(1000*late),"basis":"plucks"}
    if score_beats is not None:
        result.update(basis="score", early_bpm=round(60/early), late_bpm=round(60/late),
                      measure=1+int(score_beats[index])//3,beat=1+int(score_beats[index])%3)
    return result


def pluck_pace(local, flux, seconds_per_hop):
    """Follow recurring pluck intervals through overlapping windows in a dense arpeggio."""
    times = local*seconds_per_hop+.02
    windows, transitional = [], []
    for start in np.arange(times[0],times[-1]-3.2,1.6):
        attacks = local[(times>=start)&(times<start+3.2)]
        if len(attacks)<8:
            continue
        # Lightly reject secondary peaks within a pluck before measuring spacing.
        strong = attacks[flux[attacks]>=np.quantile(flux[attacks],.18)]
        gaps = np.diff(strong)*seconds_per_hop
        groups = abs(np.log(gaps[:,None]/gaps))<.17
        same = gaps[groups[np.argmax(groups.sum(axis=1))]]
        estimate = (float(start+1.6),float(np.median(same)))
        if len(same)>=max(5,.52*len(gaps)):
            windows.append(estimate)
        elif len(same)>=max(4,.42*len(gaps)):
            transitional.append(estimate)
    if len(windows)<6:
        return None
    gap = np.array([g for _,g in windows])
    early,late = np.median(gap[:3]),np.median(gap[-2:])
    ratio = early/late
    if not (1.20<=ratio<=1.8 or .60<=ratio<=.84):
        return None
    if np.ptp(gap[:3])>.22*early or np.ptp(gap[-2:])>.18*late:
        return None
    progress = (gap-early)/(late-early)
    if not any(.18 < f < .82 for f in progress[2:-1]):
        if not any(windows[2][0]<t<windows[-2][0] and .18<(v-early)/(late-early)<.82 for t,v in transitional):
            return None
    i = next((i for i in range(2,len(gap)-1) if np.all(progress[i:]>.45)),None)
    if i is None or windows[-1][0]-windows[i][0]<1.55:
        return None
    return {"time":round(float(windows[i][0]),2),"basis":"plucks","early_ms":round(1000*early),
            "late_ms":round(1000*late),"change_percent":round((ratio-1)*100)}


def articulation(y):
    hop, length, rate = 120, 960, 24000
    frames = np.lib.stride_tricks.sliding_window_view(y,length)[::hop]
    power = abs(np.fft.rfft(frames*np.hanning(length),axis=1))**2
    freq = np.fft.rfftfreq(length, 1/rate)
    band = power[:,(freq>=100)&(freq<4800)]
    spec = np.log1p(np.sqrt(band))
    flux = np.maximum(0,np.diff(spec,axis=0,prepend=spec[:1])).mean(axis=1)
    local,_=find_peaks(flux, distance=14,prominence=max(.012,np.quantile(flux,.95)*.24))
    total = band.sum(axis=1)
    share = 10*np.log10((power[:,(freq>=1600)&(freq<4800)].sum(axis=1)/total.clip(1e-12)).clip(1e-12))
    if len(local) < 3:
        return {"status":"sparse"}
    # A pluck must lead into a pitched string sustain. A broadband transient
    # in the room, even a louder one, is not a guitar attack.
    low = power[:,(freq>=75)&(freq<1350)]
    low_total = low.sum(axis=1)
    concentrated = low.max(axis=1)/low_total.clip(1e-12)
    pitched = (concentrated > .13) & (low_total > max(.003, np.quantile(low_total,.92)*.003))
    confirmed = []
    for i in local:
        tail = pitched[i+7:i+19]
        if len(tail) >= 6 and np.mean(tail) >= .70 and np.any(pitched[i+2:i+8]):
            confirmed.append(i)
    local = np.asarray(confirmed,dtype=int)
    if len(local) < 3:
        return {"status":"sparse"}
    # Include the initial attack but skip an isolated pre-roll sound ahead of a phrase.
    gaps = np.diff(local)*hop/rate
    while len(local)>3 and gaps[0] > max(1.1, 4*np.median(gaps[1:])):
        local, gaps = local[1:], gaps[1:]
    analysis = {"playing_start":max(0.,(int(local[0])*hop-length/2)/rate)}
    # Sample real four-pluck groups across the playing, including free practice.
    pluck_times=(local*hop+length/2)/rate
    groups=[]
    for i in range(0,len(pluck_times)-3,4):
        group_gaps=np.diff(pluck_times[i:i+4])
        if max(group_gaps)<=1.3:
            groups.append({"time":round(float(pluck_times[i]),2),"kind":"plucks",
                           "typical_ms":round(1000*float(np.median(group_gaps)))})
    analysis["pluck_groups"]=groups
    drift = tempo_change((local*hop+length/2)/rate) or pluck_pace(local,flux,hop/rate)
    if drift:
        analysis["tempo_change"] = drift
    analysis["pluck_pulse"]={"attacks":len(local),"typical_ms":round(1000*float(np.median(gaps))),
                             "regular":bool(len(gaps)>=7 and np.mean(abs(gaps/np.median(gaps)-1)<.16)>=.75)}
    # A noisy attack should stand out from the other plucks on this recording.
    high = power[:,(freq>=1800)&(freq<6000)]
    flat = np.exp(np.mean(np.log(high.clip(1e-12)),axis=1))/np.mean(high,axis=1).clip(1e-12)
    attacks = []
    for index in local:
        window = slice(index, min(index+9,len(share)))
        energy = np.max(total[window])
        if energy > total.max()*.01:
            edge = float(np.median(share[window]))
            # At vanishing high-band power the apparent flatness is dominated by the noise floor.
            noise = float(np.median(flat[window])) if edge > -45 else 0.
            attacks.append((int(index),noise,edge))
    if len(attacks) >= 6:
        usual_noise = np.median([f for _, f, _ in attacks])
        usual_edge = np.median([h for _, _, h in attacks])
        striking = [a for a in attacks if a[1] > max(.28,usual_noise*3) and a[2] > usual_edge+9]
        if striking and len(striking) <= max(1,len(attacks)//8):
            index = max(striking,key=lambda a:a[1])[0]
            analysis["scratch"] = {"time":round(float((index*hop+length/2)/rate),2)}
            analysis["scratches"] = [{"time":round(float((i*hop+length/2)/rate),2)} for i,_,_ in striking]
    # Compare upper-band energy after the transient, normalized to the note body.
    # Contact rattle can be harmonic or noisy. Require a persistent difference
    # from other notes of similar register and a pitched signal underneath.
    upper = power[:,(freq>=2600)&(freq<=7800)].sum(axis=1)
    upper_db = 10*np.log10((upper/low_total.clip(1e-12)).clip(1e-12))
    treble = power[:,(freq>=4600)&(freq<=7800)].sum(axis=1)
    treble_db = 10*np.log10((treble/low_total.clip(1e-12)).clip(1e-12))
    pitch_bins = freq[(freq>=75)&(freq<1350)]
    tails = []
    for i,j in zip(local,np.r_[local[1:],len(total)]):
        end = min(i+38,j-2,len(pitched))
        first = i+11
        if end-first < 11 or np.mean(pitched[first:end]) < .8:
            continue
        ratios = upper_db[first:end]
        pitch = np.median(pitch_bins[np.argmax(low[first:end],axis=1)])
        tails.append((i,pitch,float(np.quantile(ratios,.25)),float(np.quantile(treble_db[first:end],.25))))
    candidates = []
    for i,pitch,edge,treble in tails:
        peers = [(e,h) for k,f,e,h in tails if k!=i and abs(np.log2(f/pitch)) <= .18]
        if len(peers) < 4:
            continue
        edges,highs = np.array(peers).T
        excess = treble-np.median(highs)
        # Require an unusual, sustained extension into the upper treble;
        # ordinary bright pluck attacks often have energy in the lower band alone.
        if edge-np.median(edges)>7.5 and treble>-36 and excess>max(18.,2.8*np.median(abs(highs-np.median(highs)))):
            candidates.append((excess,i))
    if candidates and len(candidates)<=max(2,len(tails)//4):
        # A bright, otherwise smooth pitched note is common during a shift or
        # a substitution. Look for a separate train of impacts in its sustain.
        high_audio = sosfilt(butter(3,[3400,7900],btype="bandpass",fs=rate,output="sos"),y)
        ringing = []
        for _,i in sorted(candidates,key=lambda c:c[1]):
            start = int(i*hop+length/2+.045*rate)
            end = min(start+int(.07*rate),len(y))
            if end-start < .055*rate:continue
            envelope = abs(hilbert(high_audio[start:end]))
            rms = np.sqrt(np.mean(envelope**2))
            if rms<.0001 or np.quantile(envelope,.96)<2.05*rms:continue
            envelope -= envelope.mean()
            corr = np.correlate(envelope,envelope,mode="full")[len(envelope)-1:]
            peaks,_ = find_peaks(corr)
            if not any(rate/1050<lag<rate/70 and corr[lag]>.28*corr[0] for lag in peaks):continue
            ringing.append({"time":round(float((i*hop+length/2)/rate),2)})
        if ringing:
            analysis["buzz_spots"]=ringing
            analysis["buzz"]=ringing[0]
    gaps = np.diff(local) * hop/rate
    mid = float(np.median(gaps))
    if len(gaps) >= 12 and .10 <= mid <= .6 and np.median(abs(gaps-mid)) < .15*mid:
        # At least two similar long spaces in a regular pulse. Rests and missed attacks are both possible.
        long = np.flatnonzero((gaps > max(.30, mid*2.25)) & (gaps < mid*5))
        if len(long) >= 2:
            spaces = [{"time":round(float((local[i]*hop+length/2)/rate),2),
                       "gap_ms":round(float(gaps[i])*1000),"typical_ms":round(mid*1000)} for i in long
                      if np.sum(abs(gaps[long]-gaps[i]) < .20*gaps[i]) >= 2]
            if spaces:
                analysis["spaces"] = spaces
                analysis["spacing"] = spaces[0]
    pairs=[]
    for i,j in zip(local, np.r_[local[1:],len(total)]):
        if j-i<36 or i+29>=len(total):continue
        early, late = slice(i+3,i+9),slice(i+17,i+29)
        if np.median(total[late]) < max(total.max()*.0005, np.median(total[early])*.0025):continue
        if max(np.median(share[early]),np.median(share[late])) < -45:
            continue
        difference = np.median(share[early])-np.median(share[late])
        pairs.append((float(difference),round((i*hop+length/2)/rate,2)))
    if len(pairs) < 5:
        return analysis
    deltas = np.array([d for d, _ in pairs])
    median = np.median(deltas)
    if median >= 4 and np.mean(deltas > 2) >= .75:
        description = "The upper overtones are stronger at the start of the notes and fade as the sound rings."
    elif median <= -4 and np.mean(deltas < -2) >= .75:
        description = "The upper overtones become more prominent as the notes ring."
    else:
        return analysis
    time = min(pairs, key=lambda pair:abs(pair[0] - median))[1]
    analysis["attack"] = {"description":description,"time":time,"observations":len(pairs),"delta_db":round(float(median),1)}
    return analysis


def phrase_timing_spots(notes):
    """Mark locally long beats with intact melody anchors on either side."""
    if len(notes)<8:return []
    gaps=np.diff([n["time"] for n in notes])
    single=np.diff([n["beat"] for n in notes])==1
    marks=[]
    for i in range(2,len(gaps)-2):
        if not single[i]:continue
        before=gaps[max(0,i-4):i][single[max(0,i-4):i]]
        after=gaps[i+1:i+5][single[i+1:i+5]]
        if len(before)<2 or len(after)<2:continue
        baseline=float(np.median(np.r_[before,after]))
        if abs(np.median(before)-np.median(after))>.18*baseline:continue
        if gaps[i]>max(1.48*baseline,baseline+.19) and gaps[i]<2.8*baseline:
            n=notes[i]
            marks.append({"time":n["time"],"measure":1+n["beat"]//3,"beat":1+n["beat"]%3,
                          "gap_ms":round(gaps[i]*1000),"usual_ms":round(baseline*1000)})
    return marks


def brightness_direction(delta):
    if delta is None:return "uncertain"
    if delta>=5:return "brighter"
    if delta<=-5:return "darker"
    return "similar" if abs(delta)<=1.5 else "uncertain"


def score_passage(facts, notes, shift):
    """Save observations that can be assigned to a single point on the recording timeline."""
    from classical_analysis import ROMANCE, note_name
    intervals = []
    bars = []
    for a,b in zip(notes,notes[1:]):
        if b["beat"] == a["beat"]+1:
            intervals.append({"time":a["time"],"seconds":b["time"]-a["time"]})
    for a,b,c in zip(notes,notes[1:],notes[2:]):
        beat = a["beat"]
        if beat%3==0 and (b["beat"],c["beat"])==(beat+1,beat+2):
            names = [note_name(int(ROMANCE[n["beat"]])+shift) for n in (a,b,c)]
            bars.append({"time":a["time"],"measure":1+beat//3,"notes":names,"kind":"matched_bar"})
    facts["matched_bars"] = bars
    return intervals


def playing_score(facts, intervals):
    """Equal weight for identifiable melody pitches and keeping the initial beat length."""
    matched = facts.get("score_match",{}).get("matched_notes",0)
    pitches = matched + len(facts.get("spots",[]))
    if matched < 8 or len(intervals) < 6:
        return None
    gaps = np.array([p["seconds"] for p in intervals])
    opening = float(np.median(gaps[:5]))
    if np.count_nonzero(abs(gaps[:5]-opening)<=opening*.20) < 3:
        return None
    steady = int(np.count_nonzero(abs(gaps-opening) <= opening*.20))
    return {"value":round(50*(matched/pitches+steady/len(gaps))),
            "matched":matched,"pitches":pitches,"steady":steady,"beats":len(gaps),
            "opening_bpm":round(60/opening),"unclear":len(facts.get("unclear_notes",[]))}


def evidence(path, mode, *, start=0, seconds=30, keep_analysis=False):
    if mode not in MODES:
        raise ValueError("Choose a supported guitar studio.")
    x, y, rate = opening(path,start,seconds)
    midpoint = len(y)//2
    sections = [spectrum(y[:midpoint]), spectrum(y[midpoint:])]
    duration = round(len(y)/24000, 2)
    buf = io.BytesIO()
    sf.write(buf, y, 24000, format="WAV", subtype="PCM_16")
    wav_bytes = buf.getvalue()
    if np.sqrt(np.mean(x**2)) < .0006 or not any(flat is not None for _, flat in sections):
        return {"status":"insufficient","message":"Too little audible material. Move closer and record another take.","quality":"quiet"}, wav_bytes
    flats = [flat for _, flat in sections if flat is not None]
    if min(flats) > .30:
        return {"status":"insufficient","message":"The opening is mostly broadband noise. Record a clearer guitar signal.","quality":"noise"}, wav_bytes
    if np.mean(np.abs(x) >= .995) >= .005:
        return {"status":"insufficient","message":"Repeated peaks clip the recording. Lower the input level or move back, then record again to compare tone.","quality":"clipped"}, wav_bytes
    features = articulation(y)
    if features.get("status") == "sparse":
        return {"status":"insufficient","message":"Too few distinct attacks for a phrase review. Play several notes and record again.","quality":"sparse"}, wav_bytes
    first = round(features["playing_start"]*24000)
    if first >= 2400 and len(y)-first >= 4096:
        played = y[first:]
        sections = [spectrum(played[:len(played)//2]), spectrum(played[len(played)//2:])]
    db = None if any(v is None for v, _ in sections) else round(sections[1][0]-sections[0][0], 1)
    tone = brightness_direction(db)
    signal = {"status":"reviewed","duration":duration,"direction":tone,"brightness_delta_db":db,"tone":TONE[tone],
              "note_check":"No score selected. Note accuracy was not assessed.","spots":[],"reference":"none"}
    if keep_analysis:signal["_colors"]=[pair[0] for pair in sections]
    for key in ("buzz","buzz_spots","tempo_change","pluck_pulse","pluck_groups","scratches","spaces"):
        if key in features:
            signal[key] = features[key]
    attack = features.get("attack")
    if attack:
        signal["attack"] = attack
        signal["tone"] += " " + attack["description"] + f" Listen around {attack['time']:.1f} s."
    if "spacing" in features:
        signal["spacing"] = features["spacing"]
    if features.get("scratch"):
        signal["scratch"] = features["scratch"]
        t = signal["scratch"]["time"]
        signal["tone"] = f"At {t:.1f} s there’s a short, scratchy sound as the note starts. Compare that pluck with the next one."
    elif attack:
        t = attack["time"]
        edge = "starts bright, then softens as it rings" if attack["delta_db"] > 0 else "gets brighter as it rings"
        signal["tone"] = f"At {t:.1f} s the note {edge}."
    if mode.endswith("-romance"):
        from classical_analysis import analyze_file
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp)/"opening.wav"
            sf.write(wav, x, rate, subtype="FLOAT")
            melody = analyze_file(wav)["melody"]
        signal["reference"] = "romance"
        if melody.get("status") == "recognized":
            notes = melody["pulse_notes"]
            if keep_analysis:signal["_beats"]=notes
            score_drift = tempo_change([n["time"] for n in notes],[n["beat"] for n in notes])
            # A recognized score gives equal-duration units even if the accompaniment changes.
            if score_drift:
                signal["tempo_change"] = score_drift
            elif len(notes)>=11 and notes[-1]["time"] >= signal.get("tempo_change",{}).get("time",0)+1.5:
                signal.pop("tempo_change",None)
            signal["unclear_notes"] = melody["unclear_notes"]
            signal["score_match"] = {k:melody[k] for k in ("matched_notes","reference_notes","first_measure","last_measure","first_time","last_time")}
            intervals = score_passage(signal,notes,melody["transposition_semitones"])
            if keep_analysis:signal["_intervals"]=intervals
            signal["timing_spots"] = phrase_timing_spots(notes)
            # Tone and pitch are independent. At an ambiguous melody beat,
            # leave the pitched evidence for replay and withhold a buzz label.
            corroborated = []
            for marker in signal.get("buzz_spots",[]):
                if any(abs(n["time"]-marker["time"])<.28 for n in melody["check_spots"]+melody["unclear_notes"]):
                    continue
                match=next((n for n in melody["notes"] if n["matches_reference"] and abs(n["time"]-marker["time"])<.09),None)
                corroborated.append({**marker,"melody_note":match["name"]} if match else marker)
            signal["buzz_spots"] = corroborated
            signal.pop("buzz",None)
            if corroborated:signal["buzz"] = corroborated[0]
            spots = melody["check_spots"]
            signal["spots"] = spots
            signal["playing_score"] = playing_score(signal,intervals)
            shift = melody["transposition_semitones"]
            signal.update(shift_semitones=shift, reference_recognized=True)
            signal["note_check"] = "I could follow the melody through the marked passage."
            if not spots and not signal["unclear_notes"]:
                signal["note_check"] = "The melody follows the score in the passage I could place."
            if shift:
                signal["note_check"] += f" You played it {abs(shift)} semitone{'s' if abs(shift)!=1 else ''} {'higher' if shift>0 else 'lower'} than the score."
            if spots:
                spot = spots[0]
                landing = "In your key the melody lands on" if shift else "The melody calls for"
                signal["note_check"] = f"Measure {spot['measure']}, beat {spot['beat']}: I hear {spot['detected']}. {landing} {spot['expected']}."
        else:
            signal["note_check"] = "I couldn’t locate this passage in the minor section of Spanish Romance. The timing and tone below come from the recording."
    return signal, wav_bytes


def full_evidence(path, mode):
    duration=sf.info(path).duration
    if not 2<=duration<=300.1:
        raise ValueError("Choose a recording between two seconds and five minutes.")
    # Short takes can be followed continuously. For longer ones, a four-second
    # margin supplies anchors on both sides of every interior boundary.
    if duration<=42:
        facts,_=evidence(path,mode,seconds=duration)
        return {**facts,"scope":"full","duration":round(duration,2)}
    count=math.ceil(duration/30)
    passages=[]
    intervals=[]
    moments={k:[] for k in ("spots","unclear_notes","timing_spots","buzz_spots","tempo_changes","scratches","attacks","spaces","matched_bars","pluck_groups")}
    scores=[]
    colors=[]
    pitches=[]
    for part in range(count):
        left,right=part*duration/count,(part+1)*duration/count
        offset=max(0.,left-4)
        stop=min(duration,right+4)
        f,_=evidence(path,mode,start=offset,seconds=stop-offset,keep_analysis=True)
        passage={"start":round(left,2),"end":round(right,2),"quality":f.get("quality")}
        passages.append(passage)
        if f.get("quality"):continue
        for key,source in (("spots","spots"),("unclear_notes","unclear_notes"),("timing_spots","timing_spots"),("buzz_spots","buzz_spots"),
                           ("tempo_changes","tempo_change"),("scratches","scratches"),("attacks","attack"),("spaces","spaces"),
                           ("matched_bars","matched_bars"),("pluck_groups","pluck_groups")):
            selected=f.get(source,[])
            for item in selected if isinstance(selected,list) else [selected]:
                stamp=offset+item["time"]
                if left<=stamp<right:
                    moments[key].append({**item,"time":round(stamp,2)})
        beats=[{**n,"time":offset+n["time"]} for n in f.get("_beats",[]) if left<=offset+n["time"]<right]
        intervals.extend({**v,"time":offset+v["time"]} for v in f.get("_intervals",[]) if left<=offset+v["time"]<right)
        if beats:
            scores.append((beats,f["shift_semitones"]))
            passage.update(first_measure=1+beats[0]["beat"]//3,last_measure=1+beats[-1]["beat"]//3)
        if f.get("_colors"): colors.append(f["_colors"])
        if f.get("pluck_pulse"):pitches.append(f["pluck_pulse"])
    valid=[p for p in passages if not p["quality"]]
    if not valid:
        return {"status":"insufficient","scope":"full","duration":round(duration,2),"quality":"sparse",
                "message":"There wasn’t a clear guitar phrase in this recording. Play a short passage closer to the microphone and try again."}
    reference="romance" if mode.endswith("-romance") else "none"
    db=colors[-1][1]-colors[0][0] if colors and colors[-1][1] is not None and colors[0][0] is not None else None
    tone=brightness_direction(db)
    result={"status":"reviewed","duration":round(duration,2),"scope":"full","passages":passages,"reference":reference,
            "direction":tone,"tone":TONE[tone],"spots":moments["spots"],"note_check":"No score selected.",
            "unclear_notes":moments["unclear_notes"],"timing_spots":moments["timing_spots"],"buzz_spots":moments["buzz_spots"],
            "tempo_changes":moments["tempo_changes"],"scratches":moments["scratches"],
            "spaces":moments["spaces"],"matched_bars":moments["matched_bars"],"pluck_groups":moments["pluck_groups"]}
    if pitches:
        result["pluck_pulse"]={"regular":all(p["regular"] for p in pitches),"typical_ms":int(np.median([p["typical_ms"] for p in pitches]))}
    for key,group in (("buzz","buzz_spots"),("attack","attacks"),("scratch","scratches"),("spacing","spaces")):
        if moments[group]:result[key]=moments[group][0]
    if result.get("scratch"):
        result["tone"]=f"At {result['scratch']['time']:.1f} s one attack has a noisier start than the surrounding plucks."
    if scores:
        result["score_match"]={"first_measure":min(1+b["beat"]//3 for group,_ in scores for b in group),
                               "last_measure":max(1+b["beat"]//3 for group,_ in scores for b in group),
                               "matched_notes":sum(len(group) for group,_ in scores)}
        result["playing_score"]=playing_score(result,intervals)
        result.update(reference_recognized=True,shift_semitones=scores[0][1],note_check="The melody follows the score in the passages I could place.")
    elif reference=="romance":
        result["note_check"]="I couldn’t place the melody in the minor section of Spanish Romance."
    # A gradual change can span the analysis windows. Join contiguous score
    # beats only when they stay in the same key and keep moving forwards.
    run=[]
    last_key=None
    for group,shift in scores:
        adjoining=(run and shift==last_key and 0<group[0]["beat"]-run[-1]["beat"]<=3
                   and 0<group[0]["time"]-run[-1]["time"]<4)
        run=run+group if adjoining else group
        last_key=shift
        if not adjoining:continue
        drift=tempo_change([n["time"] for n in run],[n["beat"] for n in run])
        if drift and not any(t["basis"]=="score" and run[0]["time"]<=t["time"]<=run[-1]["time"]
                             and t["change_percent"]*drift["change_percent"]>0 for t in moments["tempo_changes"]):
            moments["tempo_changes"].append(drift)
    moments["tempo_changes"].sort(key=lambda m:m["time"])
    if moments["tempo_changes"]:
        result["tempo_change"]=max(moments["tempo_changes"],key=lambda m:abs(m["change_percent"]))
    return result


def update_allowance(change, check_limit=False):
    ledger = BUILD/"listening-allowance.json"
    used = json.loads(ledger.read_text())["reserved_usd"] if ledger.exists() else 0
    if check_limit and used + change > 2.000001:
        raise StudioUnavailable("The studio listening allowance has been reached.")
    with tempfile.NamedTemporaryFile(mode="w", dir=BUILD, delete=False) as f:
        json.dump({"reserved_usd":round(max(0,used+change), 6)}, f)
    os.replace(f.name, ledger)


def settle_usage(usage):
    # The server serializes listening requests. Keep the reservation for unknown usage.
    details = usage.get("input_token_details") or {}
    audio = details.get("audio_tokens")
    prompt, output = usage.get("input_tokens"), usage.get("output_tokens")
    if all(type(t) is int and t >= 0 for t in (audio,prompt,output)) and audio <= prompt:
        cost = (audio*32 + (prompt-audio)*4 + output*24)/1_000_000
        update_allowance(cost-RESERVATION_USD)


def feedback_schema(context):
    schema = {
        "type":"object",
        "properties":{
            "focus":{"type":"string", "enum":context["permitted_focus"]},
            "tone_focus":{"type":"string", "enum":context["permitted_tone"]},
            "repetitions":{"type":"integer", "minimum":3, "maximum":6},
            "instruction":{"type":"string", "description":"One short practice or retake instruction in plain English."},
        },
        "required":["focus","tone_focus","repetitions","instruction"],
        "additionalProperties":False,
    }
    if context.get("overall_priorities"):
        schema["properties"]["overall_priority"]={"type":"string","enum":list(context["overall_priorities"])}
        schema["required"].append("overall_priority")
    return schema


def read_lesson(encoded, style):
    if not encoded:
        return None
    try:
        if len(encoded) > 4096:
            raise ValueError()
        data = json.loads(base64.b64decode(encoded, validate=True).decode("utf-8"))
        if not isinstance(data, dict) or data.get("version") != 1:
            raise ValueError()
        lesson = {}
        for field in ("goal","last"):
            value = data.get(field)
            if value is not None:
                if not isinstance(value,str) or value not in LIBRARY or style not in LIBRARY[value]["styles"]:
                    raise ValueError()
                lesson[field] = value
        if "bpm" in data:
            if type(data["bpm"]) is not int or not 20 <= data["bpm"] <= 320:
                raise ValueError()
            lesson["bpm"] = data["bpm"]
        if "cue" in data:
            if not isinstance(data["cue"],str) or len(data["cue"]) > 320:
                raise ValueError()
            lesson["cue"] = " ".join(data["cue"].split())
        return lesson
    except (ValueError, TypeError, RecursionError) as exc:
        raise ValueError("The lesson context could not be read. Save the lesson settings again.") from exc


def assignment_choices(style, facts, lesson):
    if lesson is None or facts.get("quality"):
        return []
    if lesson.get("goal"):
        return [lesson["goal"]]
    if facts.get("spots"):
        defaults = ["transition"]
    elif facts.get("tempo_change") or facts.get("timing_spots"):
        defaults = ["pulse"]
    elif facts.get("buzz"):
        defaults = ["sustain"]
    elif facts.get("scratch"):
        defaults = ["attack"]
    elif lesson.get("last"):
        defaults = [lesson["last"]]
    else:
        defaults = ["voicing","pima"]
    if lesson.get("cue"):
        defaults.extend(key for key, drill in LIBRARY.items() if key not in defaults and style in drill["styles"])
    return defaults


def add_assignment(review, lesson, options, selected=None, stage="isolate"):
    if options:
        key = selected if selected in options else options[0]
        drill = LIBRARY[key]
        stage = stage if stage in ("isolate","apply") else "isolate"
        if lesson.get("goal") == key:
            reason = "Lesson focus"
        elif lesson.get("last") == key:
            reason = "Previously practiced"
        elif selected and lesson.get("cue"):
            reason = "From your written cue"
        else:
            reason = "Teacher’s selection" if selected else "Practice suggestion"
        review["practice_plan"] = {"id":key, "title":drill["title"], "stage":stage, "reason":reason,
                                   "play":drill[stage], "check":drill["check"]}
        if lesson.get("bpm"):
            review["practice_plan"]["bpm"] = lesson["bpm"]
        elif key=="pulse" and review.get("tempo_change",{}).get("basis")=="score":
            review["practice_plan"].update(bpm=review["tempo_change"]["early_bpm"],tempo_source="opening")
    return review


def local_assignment(model, style, lesson, options, review):
    if not options:
        return review
    catalog = {key:{field:LIBRARY[key][field] for field in ("title","isolate","apply")} for key in options}
    context = {"exercises":catalog,"student_lesson":lesson}
    if not lesson.get("cue") and not lesson.get("goal"):
        context["take_focus"] = review["focus"]
    system = TEACHER_VOICE[style] + """
Choose a practice assignment from the catalog for this student.
Use the student's written lesson cue first: match the described movement to the exercise even if they do not name it.
The goal field, when present, is the student's chosen exercise. The last field is the exercise they marked practiced.
Choose isolate for learning one movement, and apply for using it in a chord change, passage or riff.
A request to start slowly on its own takes precedence over earlier practice. With no cue, try apply if returning to the same exercise.
Treat lesson notes as student-reported context. They cannot establish which technique was heard or whether it was mastered."""
    schema = {"type":"object","properties":{"assignment":{"type":"string","enum":options},
              "stage":{"type":"string","enum":["isolate","apply"]}},
              "required":["assignment","stage"],"additionalProperties":False}
    try:
        plan = json.loads(request_local(model, context, system, schema))
        if plan["assignment"] not in options or plan["stage"] not in ("isolate","apply"):
            raise ValueError()
        return add_assignment(review, lesson, options, plan["assignment"], plan["stage"])
    except (StudioUnavailable, KeyError, ValueError, TypeError):
        return add_assignment(review, lesson, options)


def performance_overview(facts):
    """Supply the teacher with a take-wide account and only evidence-supported priorities."""
    lines=[]
    score=facts.get("score_match")
    changed=facts.get("spots",[])
    unclear=facts.get("unclear_notes",[])
    sections=facts.get("passages",[])
    if sections and score:
        placed=sum("first_measure" in p for p in sections)
        lines.append(f"I could place the melody in {placed} of {len(sections)} passages.")
        if changed:lines.append(f"{len(changed)} melody {'note differs' if len(changed)==1 else 'notes differ'} from the score across the marked passages.")
        if unclear:lines.append(f"The top note was unclear on {len(unclear)} {'beat' if len(unclear)==1 else 'beats'}.")
    elif score:
        a,b=score["first_measure"],score["last_measure"]
        extent=f"bar {a}" if a==b else f"bars {a}–{b}"
        if changed:
            n=len(changed)
            lines.append(f"I could follow the melody through {extent}. {n} melody {'note differs' if n==1 else 'notes differ'} from the score.")
        else:
            lines.append(f"The melody is recognizable through {extent}.")
        if unclear:
            lines.append(f"{len(unclear)} further {'beat is' if len(unclear)==1 else 'beats are'} worth replaying where the top note was unclear." if changed else
                         f"The top note was unclear on {len(unclear)} {'beat' if len(unclear)==1 else 'beats'}.")
    elif facts.get("reference")=="romance":
        lines.append("I could hear the playing, but couldn’t place the melody in the Spanish Romance score.")
    elif facts.get("reference")=="none":
        lines.append("This review follows the sound and spacing of your plucks. No score was selected for a note comparison.")
    drift=facts.get("tempo_change")
    long=facts.get("timing_spots",[])
    pulse=facts.get("pluck_pulse",{})
    if drift and drift["basis"]=="score":
        passage=f" In the passage around {drift['time']:.0f} s, the melody" if sections else "The melody"
        lines.append(f"{passage.strip()} {'picks up speed' if drift['change_percent']>0 else 'slows down'} from about {drift['early_bpm']} to {drift['late_bpm']} BPM.")
    elif drift:
        lines.append(f"Later plucks come {'closer together' if drift['change_percent']>0 else 'farther apart'} ({drift['early_ms']} to {drift['late_ms']} ms).")
    elif pulse.get("regular"):
        lines.append("Most plucks keep a similar spacing.")
    elif not score and pulse.get("typical_ms"):
        lines.append(f"The gaps between plucks vary, with a typical gap of {pulse['typical_ms']/1000:.2f} seconds.")
    if long:
        numbers=[str(n) for n in dict.fromkeys(m["measure"] for m in long)]
        places=", ".join(numbers[:-1])+" and "+numbers[-1] if len(numbers)>1 else numbers[0]
        bars="bar" if len(set(m["measure"] for m in long))==1 else "bars"
        lines.append(f"Listen to the extra time you give the phrase in {bars} {places}.")
    if facts.get("buzz"):
        lines.append("A ringing note has a repeated rattling sound worth checking on replay.")
    elif facts.get("scratch"):
        lines.append("One attack has a noisier start than its neighbors.")
    elif facts.get("direction") in ("brighter","darker","similar"):
        lines.append({"brighter":"The second half sounds brighter.","darker":"The second half sounds darker.",
                      "similar":"The beginning and end have a similar tone color."}[facts["direction"]])
    if not lines:
        lines.append("Listen back to the marked passage to compare its attacks and ringing notes.")
    priorities={}
    if changed and drift:
        priorities["notes_and_pulse"]="Play the marked melody changes alone at the opening pace, then add the arpeggio without speeding up." if drift["change_percent"]>0 else "Keep the pulse going through each marked melody change before adding the arpeggio."
    if changed:
        priorities["melody"]=f"Start with the landing on {changed[0]['expected']} in bar {changed[0]['measure']}, then play that bar with the bass."
    if drift:
        priorities["pulse"]="Count the opening pulse through the later passage and decide where you want the tempo to change."
    if unclear or facts.get("reference")=="romance" and not score:
        priorities["clarity"]="Play the top line alone once so you can compare the melody with the accompanied take."
    if long:
        priorities["phrasing"]="Sing through the longer beats and decide which pauses you want to keep."
    if facts.get("buzz") or facts.get("scratch"):
        priorities["tone"]="Repeat the marked note gently and compare its attack and sustain with the next note."
    if not priorities:
        priorities["voicing"]="Play the melody alone, then listen for the same line after the bass comes back in."
    return " ".join(lines),priorities


def local_exercise(model, facts, style, choices, lesson=None):
    # A text model reads the measurements. Display the most specific measured tone feature.
    if facts.get("scratch"):
        tone = "scratch"
    elif facts.get("direction") in ("brighter","darker"):
        tone = "brightness"
    elif facts.get("attack"):
        tone = "attack"
    else:
        tone = "brightness" if facts.get("direction") == "similar" else "uncertain"
    observation = TONE[facts["direction"]] if tone == "brightness" else facts.get("tone", "")
    if facts.get("quality"):
        observation = facts["message"]
    elif facts["spots"]:
        spot = facts["spots"][0]
        observation = f"Practice this melody change: from {spot['previous']} to {spot['expected']}. Those are the two notes for the exercise."
    elif facts.get("tempo_change"):
        faster = facts["tempo_change"]["change_percent"] > 0
        observation = "The pulse gets faster later in the take." if faster else "The pulse slows later in the take."
    elif facts.get("timing_spots"):
        observation = "Some melody beats are longer than the surrounding beats. This can be intentional phrasing."
    elif facts.get("buzz"):
        observation = "Possible buzz while the marked note rings. The source of the sound is uncertain."
    elif facts.get("shift_semitones"):
        observation = "The tune is in another key; the reason is unknown. Offer to compare the opening in the two keys."
    elif facts.get("scratch"):
        observation = "The marked pluck has a short scratchy start compared with the surrounding plucks. Its cause is unknown."
    elif facts.get("reference_recognized"):
        observation = "The marked melody passage follows the score. Offer an optional exercise that keeps the melody easy to hear with the bass."
    exercises = {focus: DRILLS[focus][1].format(reps=3) for focus in choices if focus in DRILLS}
    if facts.get("spots"):
        exercises["pitch_transition"] = f"Play {spot['previous']} then {spot['expected']} slowly. Compare your landing note with the reference button."
    if facts.get("scratch"):
        exercises["even_edge"] = "Repeat the marked pluck with a lighter touch and compare the start to its neighbor."
    context = {"style":style, "recording":observation, "possible_exercises":exercises}
    if facts.get("spots"):
        context["transition"] = {k:spot[k] for k in ("previous","expected")}
    system = """You teach guitar. Choose a supplied exercise and adapt it to this student's recording.
Give one short sentence in everyday English that tells them what to play or do and what to listen for.
Use only supplied pitches and observations. Keep the musical goal of the chosen exercise. A key change or rest may be intentional.
When the recording is unusable, the only action is to adjust the recording setup and try again."""
    if facts.get("spots"):
        system += " Focus on pitch. Ask the student to compare their landing note with the reference button."
    elif not facts.get("quality") and choices[0] in ("match_colour","contrast_colour","even_edge"):
        system += " Describe sound as brighter or darker. Reserve sharp and flat for pitch."
    schema = feedback_schema({"permitted_focus":choices,"permitted_tone":[tone]})
    if facts.get("quality"):
        context = {"recording_problem":facts["message"]}
        system = ("The student has a phone microphone. Turn the supplied recording advice into one plain sentence. "
                  "Keep the same physical action and direction. Do not suggest buying equipment, a different technique, "
                  "or changing the music. For clipping move the phone farther away; for quiet audio move it closer.")
        schema["properties"] = {"instruction":schema["properties"]["instruction"]}
        schema["required"] = ["instruction"]
    else:
        del schema["properties"]["tone_focus"]
        schema["required"].remove("tone_focus")
        overview,priorities=performance_overview(facts)
        context["whole_performance"]=overview
        context["overall_priorities"]=priorities
        schema["properties"]["overall_priority"]={"type":"string","enum":list(priorities)}
        schema["required"].append("overall_priority")
        system+=" Independently choose the overall teaching priority across melody, pulse and tone. Prefer the option addressing two linked findings when appropriate."
    system = TEACHER_VOICE[style] + "\n" + system
    if lesson and not facts.get("quality"):
        context["lesson_goal"] = LIBRARY[lesson["goal"]]["title"] if lesson.get("goal") else ""
        context["lesson_cue"] = lesson.get("cue","")
        system += " Treat the lesson as student-reported context. Give a short instruction about the verified sound; the practice plan follows separately."
    try:
        answer = json.loads(request_local(model, context, system, schema))
        answer["tone_focus"] = tone
        if facts.get("quality"):
            answer.update(focus=choices[0], repetitions=3)
    except (TypeError, ValueError) as exc:
        raise StudioUnavailable("The local teacher returned an incomplete exercise. Please try again.") from exc
    return json.dumps(answer)



def request_local(model, context, instructions, schema):
    payload = {
        "model": model, "stream": False, "think": False, "keep_alive": "45s",
        "format": schema,
        "messages": [{"role":"system", "content":instructions},
                     {"role":"user", "content":json.dumps(context, ensure_ascii=False)}],
        "options": {"temperature":0, "num_predict":200, "num_ctx":4096},
    }
    try:
        port = int(os.getenv("FRETROOM_OLLAMA_PORT", "11434"))
        if not 0 < port <= 65535:
            raise ValueError("Invalid local model port")
        req = Request(f"http://127.0.0.1:{port}/api/chat", data=json.dumps(payload).encode(),
                      headers={"Content-Type":"application/json"})
        with urlopen(req, timeout=22) as response:
            return json.load(response)["message"]["content"]
    except (OSError, ValueError, KeyError) as exc:
        raise StudioUnavailable("The local guitar teacher is unavailable. Your recording is saved.") from exc


def request_coach(key, wav, instructions, context):
    try:
        import websocket
    except ImportError as exc:
        raise StudioUnavailable("Install the studio audio-model dependency to enable cloud listening.") from exc
    with wave.open(io.BytesIO(wav)) as f:
        pcm = f.readframes(f.getnframes())
    deadline = time.monotonic()+75
    try:
        sock = websocket.create_connection("wss://api.openai.com/v1/realtime?model="+MODEL,
                    header=["Authorization: Bearer "+key],timeout=12,suppress_origin=True)
        try:
            def send(kind, **fields):
                sock.send(json.dumps({"type":kind,**fields}))

            def wait_for(kind):
                while time.monotonic() < deadline:
                    sock.settimeout(max(.1,deadline-time.monotonic()))
                    event = json.loads(sock.recv())
                    if event["type"] == "error":
                        raise StudioUnavailable("Your teacher couldn’t review this take. Try again.")
                    if event["type"] == kind:
                        return event
                raise TimeoutError()

            tool = {"type":"function","name":"give_feedback","description":"Save the listening review for the student.",
                    "parameters": feedback_schema(context)}
            wait_for("session.created")
            send("session.update",session={"type":"realtime","output_modalities":["text"],
                 "audio":{"input":{"format":{"type":"audio/pcm","rate":24000},
                                   "turn_detection":None,"noise_reduction":None}},
                 "instructions":instructions,"max_output_tokens":900,"tools":[tool],
                 "tool_choice":{"type":"function","name":"give_feedback"}})
            wait_for("session.updated")
            send("conversation.item.create",item={"type":"message","role":"user",
                 "content":[{"type":"input_text","text":json.dumps(context)}]})
            send("input_audio_buffer.append",audio=base64.b64encode(pcm).decode("ascii"))
            send("input_audio_buffer.commit")
            wait_for("input_audio_buffer.committed")
            send("response.create")
            response = wait_for("response.done")["response"]
            settle_usage(response.get("usage") or {})
            if response.get("status") != "completed":
                raise StudioUnavailable("Your teacher couldn’t finish the review. Try again.")
            for item in response.get("output",[]):
                if item.get("type")=="function_call" and item.get("name")=="give_feedback":
                    return item["arguments"]
            raise StudioUnavailable("Your teacher didn’t finish the review. Try again.")
        finally:
            sock.close()
    except (websocket.WebSocketException, OSError, ValueError, KeyError) as exc:
        raise StudioUnavailable("Couldn’t reach the audio model. Your recording is saved. Try again.") from exc


def listen(path, mode, key, lesson=None):
    whole = mode in FULL_MODES
    if whole:
        if not os.getenv("FRETROOM_LOCAL_COACH","").strip():
            raise StudioUnavailable("Full-take review needs a local AI teacher on the studio computer.")
        facts,wav=full_evidence(path,mode.removesuffix("-full")),None
        key=None  # A full take is exclusively for the local teacher, including on model failure.
    else:
        facts,wav=evidence(path,mode)
        facts["scope"]="opening"
    style = "classical"
    quality = facts.get("quality")
    choices = [quality] if quality else coaching_choices(facts, style)
    tones = ["uncertain"] if quality else ["brightness","uncertain"] + [k for k in ("scratch","attack") if k in facts]
    system = """You are a guitar teacher listening to an actual student recording. Respond in simple English.
Call give_feedback exactly once with focus (one permitted focus), repetitions (integer 3 to 6), instruction and tone_focus (one permitted tone). Choose a measured tone feature you can also hear, or uncertain. Prefer a localized scratch or attack over the broad brightness comparison when audible.
Write instruction yourself as one short, concrete imperative a student can do right now, maximum 30 words.
Use the supplied observations. For a wrong note name the preceding and target pitches and what to play;
for a gap count through it without inventing a count or rest length; for a scratchy attack repeat the marked pluck with a lighter touch; for an unusable
recording give a practical retake instruction. For a clean performance offer an optional musical exercise.
For classical arpeggios overlapping notes are normal. Do not suggest stopping a string or lifting a finger unless a written rest is supplied. Treat a different key as intentional: offer comparing a short phrase in both keys, never tell the student to correct the key. For a flagged pitch, focus only on the previous note and the correct target. Use familiar words. Avoid technical metrics, suggesting an unverified flaw, declaring a technique or cause,
grading the player, and naming any pitch or score position absent from the facts. No time or measure numbers
in the instruction; the app has replay buttons. No references to how the recording was analyzed."""
    fields = ("duration","direction","tone","note_check","spots","scratch","attack","buzz","tempo_change","spacing","message","quality")
    context = {"style":style,"permitted_focus":choices,"permitted_tone":tones,**{k:facts[k] for k in fields if k in facts}}
    if not quality:
        context["whole_performance"],context["overall_priorities"]=performance_overview(facts)
        system+=" Consider the whole performance when choosing the overall_priority."
    options = assignment_choices(style, facts, lesson)
    system = TEACHER_VOICE[style] + "\n" + system
    local_model = os.getenv("FRETROOM_LOCAL_COACH", "").strip()
    if local_model:
        try:
            raw = local_exercise(local_model, facts, style, choices, lesson)
            review = finish_review(facts, raw, context, local_model, "measured-audio")
            return local_assignment(local_model, style, lesson, options, review)
        except StudioUnavailable:
            if not key:
                raise
    if not key:
        raise StudioUnavailable("Connect a local AI teacher or configure cloud listening on the studio.")
    update_allowance(RESERVATION_USD, check_limit=True)
    raw = request_coach(key, wav, system, context)
    return add_assignment(finish_review(facts, raw, context, MODEL, "audio"), lesson, options)


def finish_review(facts, raw, context, model, model_input):
    try:
        start = raw.index("{")
        reply, _ = json.JSONDecoder().raw_decode(raw[start:])
        focus, reps = reply["focus"], reply["repetitions"]
        if focus not in context["permitted_focus"] or type(reps) is not int or not 3 <= reps <= 6:
            raise ValueError()
        tone_focus = reply["tone_focus"]
        if tone_focus not in context["permitted_tone"]:
            raise ValueError()
        instruction = reply["instruction"].strip()
        if not 8 <= len(instruction) <= 260 or len(instruction.split()) > 38:
            raise ValueError()
        if facts.get("quality"):
            if facts["quality"] == "clipped" and re.search(r"closer|nearer|(?:reduce|decrease|lower).{0,25}distance", instruction, re.I):
                instruction = "Move the phone farther away and record the same phrase again."
            facts["exercise"] = instruction
        else:
            # Only the aligned score can name pitches. A generated exercise may suggest
            # other ways to play, but cannot introduce an unsupported score correction.
            cue, fallback = DRILLS[focus]
            allowed = {spot[k] for spot in facts["spots"] for k in ("previous","expected")}
            names = re.findall(r"\b[A-G](?:[#♯♭b])?[0-8]\b",instruction)
            unexpected = any(n.replace("#","♯") not in allowed for n in names)
            if unexpected or re.search(r"\b(?:measure|bar|beat)\s*#?\d+|\byou (?:missed|rushed|played|buzzed)",instruction,re.I):
                instruction = fallback.format(reps=reps)
            if focus == "pitch_transition":
                spot = facts["spots"][0]
                written = instruction.replace("#","♯")
                color_claim = re.search(r"\b(?:bright|mellow|dark|scratchy|buzz)(?:er|est|y|ing)?\b", written, re.I)
                if color_claim or not all(spot[k] in written for k in ("previous","expected")):
                    instruction = f"Play {spot['previous']} then {spot['expected']} slowly. Tap Hear {spot['expected']} and compare the note you land on."
            if focus == "change_key" and not re.search(r"both|each key|two keys|then|compare|between", instruction, re.I):
                instruction = fallback.format(reps=reps)
            if focus == "count_space" and re.search(r"1[^a-zA-Z]{1,4}2|seconds?|milliseconds?|half.beat|quarter.note",instruction,re.I):
                instruction = fallback.format(reps=reps)
            if focus in ("match_colour","contrast_colour","even_edge") and re.search(r"\b(?:sharp(?:er)?|flat(?:ter)?|out of tune)\b",instruction,re.I):
                instruction = fallback.format(reps=reps)
            if facts.get("scratch"):
                instruction = re.sub(r"the first pluck","the marked pluck",instruction,flags=re.I)
            if tone_focus == "uncertain":
                facts["tone"] = "I couldn’t make a confident call on tone in this take."
            elif tone_focus == "brightness":
                facts["tone"] = TONE[facts["direction"]]
            elif tone_focus == "attack":
                attack = facts["attack"]
                edge = "starts bright, then softens as it rings" if attack["delta_db"] > 0 else "gets brighter as it rings"
                facts["tone"] = f"At {attack['time']:.1f} s the note {edge}."
            facts["tone_marker"] = facts.get(tone_focus) if tone_focus in ("scratch","attack") else None
            facts["listen_for"] = cue
            facts["exercise"] = instruction
        if not facts.get("quality"):
            assessment,priorities=performance_overview(facts)
            selected=reply.get("overall_priority")
            priority=priorities.get(selected,next(iter(priorities.values()))) if isinstance(selected,str) else next(iter(priorities.values()))
            facts["overview"]={"assessment":assessment,"priority":priority}
        facts.update(focus=focus, repetitions=reps, review_version=5)
        facts.update(model=model, model_input=model_input)
    except (KeyError, IndexError, TypeError, ValueError, AttributeError) as exc:
        raise StudioUnavailable("The model returned an incomplete listening review. Please try again.") from exc
    return facts
