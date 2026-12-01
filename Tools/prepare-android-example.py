"""Rebuild the offline teacher example from the same excerpt users hear in the APK."""
from pathlib import Path
import hashlib
import json

from classical_analysis import analyze_file
from classical_coach import TEACHERS, local_feedback

root = Path(__file__).resolve().parents[1]
audio = root / "GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"
facts = analyze_file(audio)
guides = {teacher: local_feedback(facts, teacher) for teacher in TEACHERS}
snapshot = {
    "audio_sha256": hashlib.sha256(audio.read_bytes()).hexdigest(),
    "duration": facts["duration"],
    "facts": {
        "status": facts["status"],
        "recording": facts["recording"],
        "melody": {key: facts["melody"].get(key) for key in ("status", "transposition_semitones", "matched_notes", "reference_notes")},
        "timing": {key: (facts["timing"] or {}).get(key) for key in ("estimated_bpm", "typical_gap_ms")},
        "moments": facts["moments"],
    },
    "teachers": guides,
}
destination = root / "Android/spanish-romance-example.json"
destination.write_text(json.dumps(snapshot, ensure_ascii=False, indent=2) + "\n")
