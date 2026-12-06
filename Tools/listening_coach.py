"""Audio coaching for the private studio. Only a deliberate listening request calls OpenAI."""
import base64
import io
import json
import math
import os
import tempfile
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

import numpy as np
from scipy.signal import find_peaks, resample_poly
import soundfile as sf

MODEL = "gpt-audio-1.5"
MODES = {"listen-classical", "listen-classical-romance", "listen-metal"}
BUILD = Path(__file__).resolve().parents[1] / "Build"
TONE = {
    "brighter": "The second half has more upper-frequency energy and sounds brighter on this recording.",
    "darker": "The second half has less upper-frequency energy and sounds darker on this recording.",
    "similar": "The two halves have similar overall brightness.",
    "uncertain": "There is no clear brightness comparison between the two halves.",
}

# The audio model chooses only from playable interventions. It cannot turn a missed
# detector event or a whole-phrase transposition into a new pitch accusation.
DRILLS = {
    "count_space": (
        "Replay the marked space. Keep counting as the sound drops away, then listen for the next pick.",
        "Loop the group on each side of the space {reps} times. Count through the gap out loud. On playback, check whether the returning attack lands on the subdivision you intended."),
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
    "pick_attack": (
        "Focus on the front edge of four consecutive attacks. Can you hear each one against the ringing sound?",
        "Loop four picked notes on one string {reps} times at a comfortable tempo. On playback, count four distinct starts on every pass."),
    "mute_release": (
        "Listen to the tail of a picked note. Does it ring under the next attack, or end before it?",
        "Loop two beats of the riff {reps} times, alternating a deliberately short ending with one that rings. On playback, identify both endings by ear."),
    "even_edge": (
        "Replay a short group of attacks at the same listening volume. Which has the most edge?",
        "Repeat the same four notes {reps} times, keeping the recording position fixed. Listen for one attack that sticks out, then repeat the group at an even level."),
}


def coaching_choices(facts, style):
    if facts["spots"]:
        return ["pitch_transition"]
    if facts.get("shift_semitones"):
        return ["change_key"]
    if facts.get("reference_recognized"):
        return ["repeat_control","voice_melody"]
    if style == "metal" and facts.get("spacing"):
        return ["count_space"]
    if facts["direction"] in ("brighter","darker"):
        return ["match_colour","contrast_colour"] if style == "classical" else ["match_colour","even_edge"]
    if facts.get("attack") and style == "metal":
        return ["pick_attack","mute_release"]
    if style == "classical":
        return ["voice_melody","join_notes","even_edge","match_colour"]
    return ["pick_attack","mute_release","even_edge","match_colour"]


class StudioUnavailable(Exception):
    pass


def opening(path):
    with sf.SoundFile(path) as f:
        if f.format not in ("WAV", "WAVEX") or not 8000 <= f.samplerate <= 96000 or not 1 <= f.channels <= 2:
            raise ValueError("Choose a mono or stereo WAV recording.")
        if len(f) < 2*f.samplerate:
            raise ValueError("Record at least two seconds of playing.")
        rate = f.samplerate
        channels = f.read(30*rate, always_2d=True, dtype="float32")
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
    analysis = {}
    gaps = np.diff(local) * hop/rate
    mid = float(np.median(gaps))
    if len(gaps) >= 12 and .10 <= mid <= .6 and np.median(abs(gaps-mid)) < .15*mid:
        # At least two similar long spaces in a regular pulse. Rests and missed attacks are both possible.
        long = np.flatnonzero((gaps > max(.30, mid*2.25)) & (gaps < mid*5))
        if len(long) >= 2:
            i = next((i for i in long if np.sum(abs(gaps[long]-gaps[i]) < .20*gaps[i]) >= 2), None)
            if i is not None:
                analysis["spacing"] = {"time":round(float((local[i]*hop+length/2)/rate),2),
                                       "gap_ms":round(float(gaps[i])*1000),"typical_ms":round(mid*1000)}
    pairs=[]
    for i,j in zip(local, np.r_[local[1:],len(total)]):
        if j-i<36 or i+29>=len(total):continue
        early, late = slice(i+3,i+9),slice(i+17,i+29)
        if np.median(total[late]) < max(total.max()*.0005, np.median(total[early])*.0025):continue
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


def evidence(path, mode):
    if mode not in MODES:
        raise ValueError("Choose a supported guitar studio.")
    x, y, rate = opening(path)
    midpoint = len(y)//2
    sections = [spectrum(y[:midpoint]), spectrum(y[midpoint:])]
    duration = round(len(y)/24000, 2)
    if np.sqrt(np.mean(x**2)) < .0006 or not any(flat is not None for _, flat in sections):
        return {"status":"insufficient","message":"Too little audible material. Move closer and record another take."}, None
    flats = [flat for _, flat in sections if flat is not None]
    if min(flats) > .30:
        return {"status":"insufficient","message":"The opening is mostly broadband noise. Record a clearer guitar signal."}, None
    if np.mean(np.abs(x) >= .995) >= .005:
        return {"status":"insufficient","message":"Repeated peaks clip the recording. Lower the input level or move back, then record again to compare tone."}, None
    features = articulation(y)
    if features.get("status") == "sparse":
        return {"status":"insufficient","message":"Too few distinct attacks for a phrase review. Play several notes and record again."}, None
    db = None if any(v is None for v, _ in sections) else round(sections[1][0]-sections[0][0], 1)
    tone = "uncertain" if db is None else "brighter" if db >= 5 else "darker" if db <= -5 else "similar" if abs(db) <= 1.5 else "uncertain"
    signal = {"status":"reviewed","duration":duration,"direction":tone,"brightness_delta_db":db,"tone":TONE[tone],
              "note_check":"No score selected. Note accuracy was not assessed.","spots":[],"reference":"none"}
    attack = features.get("attack")
    if attack:
        signal["attack"] = attack
        signal["tone"] += " " + attack["description"] + f" Listen around {attack['time']:.1f} s."
    if "spacing" in features:
        signal["spacing"] = features["spacing"]
    buf = io.BytesIO()
    sf.write(buf, y, 24000, format="WAV", subtype="PCM_16")
    if mode.endswith("-romance"):
        from classical_analysis import analyze_file
        with tempfile.TemporaryDirectory() as tmp:
            wav = Path(tmp)/"opening.wav"
            sf.write(wav, x, rate, subtype="FLOAT")
            melody = analyze_file(wav)["melody"]
        signal["reference"] = "romance"
        if melody.get("status") == "recognized":
            spots = melody["check_spots"]
            signal["spots"] = spots
            shift = melody["transposition_semitones"]
            signal.update(shift_semitones=shift, reference_recognized=True)
            signal["note_check"] = (f"{melody['matched_notes']} of {melody['reference_notes']} opening melody notes matched." if spots
                                    else "The opening melody was recognized. No specific wrong note was flagged.")
            if shift:
                signal["note_check"] += f" The opening aligns {shift:+d} semitones from the reference."
            if spots:
                spot = spots[0]
                signal["note_check"] += f" At {spot['time']:.1f} s the pitch model estimated {spot['detected']} where the melody suggests {spot['expected']}. Replay to check."
        else:
            signal["note_check"] = "The pitch model could not reliably match this opening to Spanish Romance."
    return signal, buf.getvalue()


def reserve_request():
    # The studio serializes reviews. Bound the charge even if a request times out after delivery.
    ledger = BUILD/"listening-allowance.json"
    used = json.loads(ledger.read_text())["reserved_usd"] if ledger.exists() else 0
    if used + .03 > 2.000001:
        raise StudioUnavailable("The studio listening allowance has been reached.")
    with tempfile.NamedTemporaryFile(mode="w", dir=BUILD, delete=False) as f:
        json.dump({"reserved_usd":round(used+.03, 2)}, f)
    os.replace(f.name, ledger)


def listen(path, mode, key):
    facts, wav = evidence(path, mode)
    if wav is None:
        return facts
    if not key:
        raise StudioUnavailable("Live model listening needs an OpenAI key on the studio computer.")
    style = "metal" if mode == "listen-metal" else "classical"
    choices = coaching_choices(facts, style)
    system = """Listen to the guitar recording and choose a concrete replay focus and practice exercise.
Use the measured tone and pitch evidence. A missed detection is not evidence of a wrong pitch.
The student wants a short useful practice plan, not a grade. Select the most helpful permitted focus
for the recorded sound and the stated style. Select a dose of 3 to 6 repetitions. Return ONLY a JSON
object with focus (exact string from permitted_focus) and repetitions (integer)."""
    context = {"practice_style":style, "permitted_focus":choices, "attack_envelope":facts.get("attack",{}), "spacing":facts.get("spacing",{}),
               **{k:facts[k] for k in ("duration","direction","brightness_delta_db","note_check")}}
    payload = {"model":MODEL, "store":False, "modalities":["text"], "temperature":0, "max_completion_tokens":360,
               "messages":[{"role":"system","content":system},{"role":"user","content":[
                   {"type":"text","text":json.dumps(context)},
                   {"type":"input_audio","input_audio":{"format":"wav","data":base64.b64encode(wav).decode("ascii")}}]}]}
    req = Request("https://api.openai.com/v1/chat/completions", data=json.dumps(payload).encode(),
                  headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
    reserve_request()
    try:
        with urlopen(req, timeout=80) as response:
            body = json.load(response)
    except (HTTPError, URLError, TimeoutError) as exc:
        raise StudioUnavailable("The audio model is unavailable. Your recording is saved. Try again later.") from exc
    try:
        choice = body["choices"][0]
        raw = choice["message"]["content"].strip()
        if raw.startswith("```") and raw.endswith("```"):
            raw = raw.split("\n",1)[1][:-3]
        reply = json.loads(raw)
        focus, reps = reply["focus"], reply["repetitions"]
        if choice["finish_reason"] != "stop" or focus not in choices or type(reps) is not int or not 3 <= reps <= 6:
            raise ValueError()
        cue, exercise = DRILLS[focus]
        facts.update(focus=focus, repetitions=reps, listen_for=cue, exercise=exercise.format(reps=reps))
        facts["model"] = body["model"]
    except (KeyError, IndexError, TypeError, ValueError, AttributeError) as exc:
        raise StudioUnavailable("The model returned an incomplete listening review. Please try again.") from exc
    return facts
