"""Optional, bounded OpenAI coaching from measurements. Never sends the audio or the key to the browser."""
import json
import os
from pathlib import Path
import re
import threading
from urllib.error import HTTPError, URLError
from urllib.request import Request, urlopen

ROOT=Path(__file__).resolve().parents[1]
MODEL="gpt-5.4-mini-2026-03-17"
_lock=threading.Lock()
SCHEMA={"type":"object","additionalProperties":False,"properties":{
    "headline":{"type":"string"},"observation":{"type":"string"},
    "practice":{"type":"array","items":{"type":"string"},"minItems":3,"maxItems":3},
    "caveat":{"type":"string"}},"required":["headline","observation","practice","caveat"]}
INSTRUCTIONS="""You are a concise, thoughtful classical guitar practice coach.
You receive measurements, not audio. Do not claim you listened to the recording.
The piece is the opening minor section of Spanish Romance, a melody over triplet arpeggios in 3/4.
Use only supplied evidence for statements about this take. Transposition/capo is not a wrong-note error.
Possible note checks are estimates, never certain mistakes. Long detected gaps may be missed plucks or intentional rubato.
Do not infer buzzing, tone, hand position, technique, fingering, or melody/accompaniment loudness from these measurements.
Do not turn detector matches or variation into an overall score, grade, or confidence percentage.
If there are no flagged issues, do not invent one. Offer a modest next exercise.
Write a headline of at most 8 words, one observation under 45 words, exactly three practical steps
of at most 22 words each, and a caveat under 25 words. No follow-up questions, Markdown, or emojis.
Make the exercise concrete: a short phrase, a comfortable tempo, an explicit listening target, and a repeat.
The three steps must serve different purposes: first listen, then isolate a small section, then restore the arpeggio and retest.
Refer to timestamp buttons, replay and 75% playback when useful. Do not assume an automatic loop control exists. Do not give three repetitive versions of the same exercise.
Slower playback is for listening; ask the player to use a comfortable playing tempo separately. Do not invent exact loop times.
Step 1 is an app listening action, such as replaying a timestamp at 75% playback. Step 2 is the person playing the phrase themselves, melody alone.
Step 3 restores the accompaniment and records a new take. Looping or slowing the recording does not isolate a melody voice.
Use supplied note labels verbatim, such as G4 and G♯4. Do not append 'natural', 'sharp' or another accidental to those labels.
When tempo is uncertain, say comfortable slow tempo. Rubato is a musical choice, not automatically an error.
Use 'this take' rather than assuming the recording is the user's own. An example performance is a demo.
"""



# The four sample teachers mirror Teaching.swift. These are fictional teaching profiles,
# not learned replicas; changing teacher changes instruction, never measured evidence.
TEACHERS={
    "jun":{"name":"Jun Park","focus":"Pitch & clarity","cue":"Find the note, let it ring, then connect it to the next.",
           "approach":"Prioritize uncertain melody-note checks. Ask the player to compare two adjacent melody notes slowly. Never diagnose intonation from semitone matches.",
           "exercise":"Play two adjacent melody notes slowly, confirming each pitch before connecting them."},
    "maya":{"name":"Maya Reyes","focus":"Rhythm & groove","cue":"Count out loud through the space between attacks.",
            "approach":"Prioritize pulse, spacing and transitions. Count triplets aloud while playing two bars. Respect rubato; a detected gap is not automatically an error.",
            "exercise":"Count one-and-a, two-and-a, three-and-a while playing two bars at a comfortable tempo."},
    "theo":{"name":"Theo Brooks","focus":"Touch & phrasing","cue":"Bring the melody forward and keep the answering notes light.",
            "approach":"Prioritize phrase shape and intentional breathing as listening exercises. Measurements cannot judge dynamics, tone, hand position or melody balance; do not assert these were observed.",
            "exercise":"Play the melody alone in a two-bar phrase, choosing where it should rise and settle."},
    "sora":{"name":"Sora Han","focus":"Melody by ear","cue":"Sing the distance between the notes before you reach for a fret.",
            "approach":"Prioritize ear-led practice. Have the player replay, sing, then find a short melody by ear. Do not imply the recording's voices have been isolated.",
            "exercise":"Sing the first three melody notes from memory, then find and play them on the guitar."}
}

def key_from_file(path=None):
    if path:
        data=Path(path).read_text()
        keys=re.findall(r"sk-[A-Za-z0-9_-]{20,}",data)
        if len(keys)!=1:
            raise ValueError("The key file must contain exactly one API key.")
        return keys[0]
    return os.environ.get("OPENAI_API_KEY","").strip()


def melody_change(melody):
    notes = melody.get("notes", [])
    for before, after in zip(notes, notes[1:]):
        if before["matches_reference"] and after["matches_reference"] and before["name"] != after["name"]:
            return before, after
    return None


def teacher_listening_point(facts, teacher):
    melody = facts.get("melody") or {}
    if teacher in ("jun", "sora") and melody.get("status") == "recognized":
        spots = melody.get("check_spots") or []
        if teacher == "jun" and spots:
            return spots[0]
        change = melody_change(melody)
        if change:
            before, after = change
            return {"time": before["time"], "label": f"Melody · {before['name']} to {after['name']}"}
    gaps = [m for m in facts.get("moments", []) if m.get("gap_ms")]
    if gaps:
        return max(gaps, key=lambda m: m["gap_ms"])
    return None


def teacher_observation(facts, teacher):
    """Select a measured detail that fits the teacher's listening exercise."""
    melody = facts.get("melody") or {}
    timing = facts.get("timing") or {}
    if teacher == "jun" and melody.get("status") == "recognized":
        spots = melody.get("check_spots") or []
        if spots:
            spot = spots[0]
            return f"At {spot['time']:.1f}s the estimate found {spot['detected']} where the reference suggests {spot['expected']}. Listen to that change."
        if melody.get("reference_notes"):
            return f"The melody estimate matched {melody['matched_notes']} of {melody['reference_notes']} reference notes in the opening."
    if teacher == "maya" and timing.get("typical_gap_ms"):
        return f"The typical space between detected plucks was {timing['typical_gap_ms']} ms. Count three plucks per beat as you replay the opening."
    if teacher == "theo":
        gaps = [m for m in facts.get("moments", []) if m.get("gap_ms")]
        if gaps:
            gap = max(gaps, key=lambda m: m["gap_ms"])
            return f"At {gap['time']:.1f}s the detector measured {gap['gap_ms']} ms between attacks. Listen for whether that space feels like a phrase ending."
    if teacher == "sora" and melody.get("status") == "recognized":
        change = melody_change(melody)
        if change:
            before, after = change
            return f"At {before['time']:.1f}s the matched melody moves from {before['name']} to {after['name']}. Sing that interval, then find it on the guitar."
    return facts.get("summary", "Listen back and choose a small section to practice.")


def local_feedback(facts, teacher="jun"):
    profile=TEACHERS.get(teacher,TEACHERS["jun"])
    quiet=facts.get("status")=="too_quiet"
    uncertain=not facts.get("timing",{}).get("estimated_bpm") if facts.get("timing") else True
    moments=facts.get("moments",[])
    if quiet:
        steps=["Place the phone about an arm's length from the guitar in a quiet room.",
               "Record 15–25 seconds of the opening without speaking over the music.",
               "Check that you can hear the guitar clearly, then analyze the new take."]
    elif uncertain and facts.get("melody",{}).get("status")!="recognized":
        steps=["Play back the take and check that the guitar is clearly audible above room noise.",
               "Place the phone about an arm's length away and record the opening at a comfortable slow tempo.",
               "Try the new take. Use your ears if the melody or timing remains uncertain."]
    elif moments:
        steps=["Replay the first highlighted moment and decide whether the space or note was intentional.",
               "Isolate two bars around that moment. Play the melody alone, then restore the arpeggio.",
               "Repeat at a comfortable slower pulse, keeping the melody clear, then record another take."]
    else:
        steps=["Listen back to the opening two bars and follow the top-string melody.",
               "Repeat those bars at a comfortable slower pulse with three arpeggio plucks per beat.",
               "Bring the tempo back gradually, then record another take and compare the spacing."]
    if quiet or (uncertain and facts.get("melody",{}).get("status") != "recognized"):
        next_take = {
            "jun":"Play the opening melody alone so you can check each pitch on playback.",
            "maya":"Count in one bar, then record two bars of triplets at a comfortable tempo.",
            "theo":"Record one short phrase and listen for where you want it to breathe.",
            "sora":"Sing the opening phrase privately, then record just the notes you found on the guitar.",
        }
        steps[1] = next_take[teacher]
    else:
        steps[1] = profile["exercise"]
    return {"source":"local","teacher_id":teacher,"teacher_name":profile["name"],"teacher_focus":profile["focus"],"simulated":True,"headline":profile["focus"],
            "observation":teacher_observation(facts, teacher), "listening_point":teacher_listening_point(facts, teacher),
            "practice":steps,"caveat":"These are detector estimates; use your ears to confirm each highlighted moment."}


def practice_feedback(facts, key, *, sample=False, budget_usd=2, teacher="jun"):
    """Single-teacher API retained for the browser and earlier Android versions."""
    if teacher not in TEACHERS:
        teacher = "jun"
    return faculty_feedback(facts, key, [teacher], sample=sample, budget_usd=budget_usd)[teacher]


def faculty_feedback(facts, key, teachers, *, sample=False, budget_usd=2):
    if not teachers or len(set(teachers)) != len(teachers) or any(t not in TEACHERS for t in teachers):
        raise ValueError("Unknown or duplicate teacher")
    fallback = {t: local_feedback(facts, t) for t in teachers}
    def unavailable(reason):
        for guide in fallback.values():
            guide["availability"] = reason
        return fallback

    if (not key or facts.get("status")=="too_quiet" or
            (not (facts.get("timing") or {}).get("estimated_bpm") and facts.get("melody",{}).get("status")!="recognized")):
        return fallback
    # One short request per take. Persistent local accounting protects the demo budget across restarts.
    usage_file=ROOT/"Build/openai-demo-usage.json"
    with _lock:
        try: usage=json.loads(usage_file.read_text())
        except (FileNotFoundError,ValueError): usage={"requests":0,"estimated_usd":0,"input_tokens":0,"output_tokens":0}
        if usage["estimated_usd"]+.03>budget_usd or usage["requests"]>=100:
            return unavailable("The demo's AI limit was reached; local feedback is still available.")
        timing={k:v for k,v in (facts.get("timing") or {}).items() if k!="onsets"}
        melody={k:v for k,v in facts.get("melody",{}).items() if k!="notes"}
        evidence={"piece":"Spanish Romance — opening","example_recording":sample,"duration":facts["duration"],
                  "recording":facts["recording"],"timing":timing,"melody":melody,"listen_back_moments":facts.get("moments",[])}
        schema = SCHEMA
        multiple = len(teachers) > 1
        if multiple:
            schema = {"type":"object", "properties":{t:SCHEMA for t in teachers},
                      "additionalProperties":False, "required":list(teachers)}
        profiles = "\n".join(f"{t} — {TEACHERS[t]['name']}: {TEACHERS[t]['approach']}" for t in teachers)
        instructions = (INSTRUCTIONS + "\nTeaching profiles:\n" + profiles +
                        "\nWrite each teacher's own observation and exercise from their assigned focus. "
                        "Keep observations to one sentence. Use timestamps only from the supplied evidence.")
        if multiple:
            instructions += (
                "\nThe player sees all observations together. Give each a different listening task. "
                "Jun should discuss the matched pitches or a possible note change. Maya should use "
                "a measured typical gap or pulse to suggest a counting exercise. Theo should ask "
                "how a pause or transition shapes the phrase. Sora should invite the player to sing "
                "a measured interval and find it by ear. Use the supplied evidence when available. "
                "For a timestamp, write seconds explicitly, such as 'at 2.2 s'."
            )
        points = {t:fallback[t]["listening_point"] for t in teachers if fallback[t]["listening_point"]}
        if points:
            instructions += "\nBase each listening exercise on the supplied marker for that profile: " + json.dumps(points)
        payload = {"model":MODEL, "instructions":instructions, "input":json.dumps(evidence), "store":False,
                   "max_output_tokens":700 * len(teachers),
                   "text":{"format":{"type":"json_schema", "name":"classical_practice_plan",
                                     "strict":True, "schema":schema}}}
        request=Request("https://api.openai.com/v1/responses",data=json.dumps(payload).encode(),
                        headers={"Authorization":"Bearer "+key,"Content-Type":"application/json"})
        # Count attempts before the network call, including outages and timeouts.
        usage["requests"]+=1
        usage_file.parent.mkdir(parents=True,exist_ok=True)
        usage_file.write_text(json.dumps(usage,indent=2)+"\n")
        try:
            with urlopen(request,timeout=25 if not multiple else 65) as response:
                body=json.load(response)
            tokens=body.get("usage",{})
            inp,out=int(tokens.get("input_tokens",0)),int(tokens.get("output_tokens",0))
            usage["input_tokens"]+=inp;usage["output_tokens"]+=out
            usage["estimated_usd"]=round(usage["estimated_usd"]+(inp*.75+out*4.5)/1_000_000,6)
            usage_file.write_text(json.dumps(usage,indent=2)+"\n")
            text="".join(part.get("text","") for item in body.get("output",[]) for part in item.get("content",[]) if part.get("type")=="output_text")
            result=json.loads(text)
            guides = result if multiple else {teachers[0]:result}
            if not isinstance(guides, dict) or set(guides) != set(teachers):
                raise ValueError("Incomplete teacher feedback")
            return {t: {**checked_guide(t, guides[t]), "listening_point":points.get(t)} for t in teachers}
        except (HTTPError,URLError,TimeoutError,ValueError,KeyError,TypeError,OSError):
            return unavailable("AI advice is temporarily unavailable; your measured feedback is ready.")


def checked_guide(teacher, result):
    if not isinstance(result, dict):
        raise ValueError("Invalid teacher feedback")
    if set(result)!=set(SCHEMA["required"]) or not isinstance(result["practice"],list) or len(result["practice"])!=3:
        raise ValueError("Invalid practice response")
    if not all(isinstance(value,str) and len(value)<1000 for value in [result["headline"],result["observation"],result["caveat"],*result["practice"]]):
        raise ValueError("Invalid practice text")
    if any(re.search(r"[A-G][♯♭#b][0-9]?\s+natural\b", value, re.I)
           for value in [result["headline"],result["observation"],*result["practice"]]):
        raise ValueError("Contradictory note spelling")
    profile = TEACHERS[teacher]
    return {"source":"openai", "model":MODEL, "teacher_id":teacher, "teacher_name":profile["name"],
            "teacher_focus":profile["focus"], "simulated":True, **result}
