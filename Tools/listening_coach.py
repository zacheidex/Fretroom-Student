"""Audio coaching for the private studio. Review the first 30 seconds of a saved guitar take."""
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
import websocket

import numpy as np
from scipy.signal import find_peaks, resample_poly
import soundfile as sf

MODEL = "gpt-realtime-2.1"
RESERVATION_USD = .045
MODES = {"listen-classical", "listen-classical-romance", "listen-metal"}
BUILD = Path(__file__).resolve().parents[1] / "Build"
TONE = {
    "brighter": "The notes sound brighter in the second half.",
    "darker": "The notes sound darker in the second half.",
    "similar": "The beginning and end sound about equally bright.",
    "uncertain": "The change in tone is too subtle for me to judge confidently.",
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
    if facts.get("scratch"):
        return ["even_edge"]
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


def evidence(path, mode):
    if mode not in MODES:
        raise ValueError("Choose a supported guitar studio.")
    x, y, rate = opening(path)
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
            spots = melody["check_spots"]
            signal["spots"] = spots
            shift = melody["transposition_semitones"]
            signal.update(shift_semitones=shift, reference_recognized=True)
            signal["note_check"] = "The opening melody matches where I could follow it."
            if shift:
                signal["note_check"] += f" You played it {abs(shift)} semitone{'s' if abs(shift)!=1 else ''} {'higher' if shift>0 else 'lower'} than the score."
            if spots:
                spot = spots[0]
                signal["note_check"] = f"Measure {spot['measure']}, beat {spot['beat']}: I hear {spot['detected']}. The melody calls for {spot['expected']}."
        else:
            signal["note_check"] = "I couldn’t place this take in the Spanish Romance opening."
    return signal, wav_bytes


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


def request_coach(key, wav, instructions, context):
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
                    "parameters":{"type":"object","properties":{
                        "focus":{"type":"string","enum":context["permitted_focus"]},
                        "tone_focus":{"type":"string","enum":context["permitted_tone"]},
                        "repetitions":{"type":"integer","minimum":3,"maximum":6},
                        "instruction":{"type":"string","description":"One short practice or retake instruction in plain English."}},
                        "required":["focus","tone_focus","repetitions","instruction"],"additionalProperties":False}}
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


def listen(path, mode, key):
    facts, wav = evidence(path, mode)
    if not key:
        raise StudioUnavailable("Connect the studio to OpenAI to review this recording.")
    style = "metal" if mode == "listen-metal" else "classical"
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
    fields = ("duration","direction","tone","note_check","spots","scratch","attack","spacing","message","quality")
    context = {"style":style,"permitted_focus":choices,"permitted_tone":tones,**{k:facts[k] for k in fields if k in facts}}
    update_allowance(RESERVATION_USD, check_limit=True)
    raw = request_coach(key,wav,system,context)
    try:
        start = raw.index("{")
        reply, _ = json.JSONDecoder().raw_decode(raw[start:])
        focus, reps = reply["focus"], reply["repetitions"]
        if focus not in choices or type(reps) is not int or not 3 <= reps <= 6:
            raise ValueError()
        tone_focus = reply["tone_focus"]
        if tone_focus not in tones:
            raise ValueError()
        instruction = reply["instruction"].strip()
        if not 8 <= len(instruction) <= 260 or len(instruction.split()) > 38:
            raise ValueError()
        if quality:
            facts["exercise"] = instruction
        else:
            # Only the aligned score can name pitches. A generated exercise may suggest
            # other ways to play, but cannot introduce an unsupported score correction.
            cue, fallback = DRILLS[focus]
            allowed = {spot[k] for spot in facts["spots"] for k in ("previous","detected","expected")}
            names = re.findall(r"\b[A-G](?:[#♯♭b])?[0-8]\b",instruction)
            unexpected = any(n.replace("#","♯") not in allowed for n in names)
            if unexpected or re.search(r"\b(?:measure|bar|beat)\s*#?\d+|\byou (?:missed|rushed|played|buzzed)",instruction,re.I):
                instruction = fallback.format(reps=reps)
            if focus == "change_key" and re.search(r"^(shift|transpose|move).*?(lower|higher|down|up)",instruction,re.I):
                instruction = fallback.format(reps=reps)
            if focus == "count_space" and re.search(r"1[^a-zA-Z]{1,4}2",instruction):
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
        facts.update(focus=focus, repetitions=reps, review_version=2)
        facts["model"] = MODEL
    except (KeyError, IndexError, TypeError, ValueError, AttributeError) as exc:
        raise StudioUnavailable("The model returned an incomplete listening review. Please try again.") from exc
    return facts
