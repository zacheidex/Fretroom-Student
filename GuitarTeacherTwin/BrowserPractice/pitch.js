"use strict";

const GuitarEar = (() => {
  const names = ["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"];
  const noteName = pitch => names[Math.round(pitch) % 12] + (Math.floor(Math.round(pitch) / 12) - 1);
  const frequency = midi => 440 * Math.pow(2, (midi - 69) / 12);

  // The same 640-sample YIN window, onset gate, and sample clock used in the native classroom.
  class Tracker {
    constructor(sampleRate) {
      this.stride = Math.max(1, Math.round(sampleRate / 12000));
      this.rate = sampleRate / this.stride;
      this.samples = [];
      this.count = 0; this.partial = 0; this.processed = 0;
      this.previous = 0; this.floor = 0.00025; this.last = -10; this.pending = null;
      this.note = null; this.candidate = null; this.stable = 0; this.quiet = 0;
    }
    estimate(x, at) {
      const upper = Math.min(320, Math.floor(this.rate / 66));
      const lower = Math.max(2, Math.floor(this.rate / 1400));
      let before = 1, prev = 1, sum = 0;
      for (let lag = 1; lag <= upper; lag++) {
        let diff = 0;
        for (let i = at; i < at + 640 - upper; i++) {
          const d = x[i] - x[i + lag];
          diff += d * d;
        }
        sum += diff;
        const v = sum > 0 ? diff * lag / sum : 1;
        if (lag > lower && prev < 0.10 && prev <= before && prev < v) {
          const curve = before - 2 * prev + v;
          const delta = curve > 0 ? Math.max(-0.5, Math.min(0.5, (before - v) / (2 * curve))) : 0;
          return 69 + 12 * Math.log2(this.rate / (lag - 1 + delta) / 440);
        }
        before = prev; prev = v;
      }
      return null;
    }
    consume(input) {
      for (const value of input) {
        this.partial += value;
        if (++this.count === this.stride) {
          this.samples.push(this.partial / this.stride);
          this.count = 0; this.partial = 0;
        }
      }
      const hits = [];
      let at = 0;
      for (; this.samples.length - at >= 640; at += 128, this.processed += 128) {
        let power = 0;
        for (let i = at + 512; i < at + 640; i++) power += this.samples[i] ** 2;
        const level = Math.sqrt(power / 128);
        const gate = Math.max(0.0011, Math.min(0.012, this.floor * 3));
        const end = (this.processed + 640) / this.rate;
        if (level < gate) {
          this.floor = 0.97 * this.floor + 0.03 * level;
          if (++this.quiet >= 4) { this.note = this.candidate = this.pending = null; this.stable = 0; }
        } else {
          if (this.pending === null && level > Math.max(gate * 1.4, this.previous * 1.65) && end - this.last > 0.09) {
            this.pending = Math.max(0, end - 128 / this.rate);
          }
          this.quiet = 0;
        }
        this.previous = Math.max(level, this.previous * 0.71);
        const pitch = level >= gate ? this.estimate(this.samples, at) : null;
        if (pitch === null) { this.stable = 0; this.candidate = null; continue; }
        const note = Math.round(pitch);
        if (note === this.candidate) this.stable++; else { this.candidate = note; this.stable = 1; }
        if (this.pending !== null && end - this.pending > 0.12) this.pending = null;
        const settled = this.pending === null || end - this.pending >= 640 / this.rate;
        if (settled && this.stable >= 3 && end - this.last > 0.095 && (note !== this.note || this.pending !== null)) {
          this.last = this.pending ?? Math.max(0, end - 448 / this.rate);
          hits.push({pitch, time: this.last, level});
          this.note = note; this.pending = null;
        }
      }
      this.samples = this.samples.slice(at);
      return hits;
    }
  }

  function assess(notes, played, bpm) {
    const beat = 60 / bpm, n = notes.length, m = played.length;
    function align(origin) {
      const w = m + 1, cost = new Float64Array((n + 1) * w), path = new Uint8Array(cost.length);
      for (let i = 1; i <= n; i++) { cost[i*w] = i; path[i*w] = 1; }
      for (let j = 1; j <= m; j++) { cost[j] = j * 0.85; path[j] = 2; }
      for (let i = 1; i <= n; i++) for (let j = 1; j <= m; j++) {
        const pos = i*w+j, target = notes[i-1], hit = played[j-1];
        const offset = (hit.time - origin) / beat - target.beat;
        const neighbor = Math.min(n-1, Math.max(0, offset < 0 ? i-2 : i));
        const gap = neighbor === i-1 ? 1 : Math.abs(notes[neighbor].beat - target.beat);
        const pair = cost[pos-w-1] + Math.min(1.15, Math.abs(hit.pitch - target.midi) * 0.35) + Math.min(2.1, Math.abs(offset) * 1.35 / Math.max(0.25, gap));
        const miss = cost[pos-w]+1, extra = cost[pos-1]+0.85;
        path[pos] = pair <= Math.min(miss, extra) ? 0 : miss <= extra ? 1 : 2;
        cost[pos] = Math.min(pair, miss, extra);
      }
      const indices = Array(n).fill(null);
      let i = n, j = m, extras = 0;
      while (i || j) {
        const step = path[i*w+j];
        if (step === 0) indices[--i] = --j;
        else if (step === 1) i--;
        else { j--; extras++; }
      }
      return {indices, extras, origin, cost: cost[n*w+m]};
    }
    const first = played[0]?.time ?? 0;
    const shift=m ? Math.round(played[0].pitch)-notes[0].midi : 0;
    const transposed=shift!==0 && n===m && notes.every((note,i)=>Math.round(played[i].pitch)-note.midi===shift);
    let best=transposed ? {indices:notes.map((_,i)=>i),extras:0,origin:first,cost:0} : align(first);
    if (!transposed && shift!==0) {
      const origins = notes.slice(1,3).filter(x => x.midi === Math.round(played[0].pitch)).map(x => first - x.beat * beat);
      for (const hit of played.slice(1,3)) if (Math.round(hit.pitch) === notes[0].midi) origins.push(hit.time);
      for (const origin of origins) { const trial = align(origin); if (trial.cost + 0.35 < best.cost) best = trial; }
    }
    const rows = notes.map((target, i) => {
      const hit = played[best.indices[i]];
      const delta = i && hit ? hit.time - best.origin - target.beat * beat : null;
      return {target, hit, delta, index:i, pitchOK: !!hit && Math.abs(Math.round((hit.pitch-target.midi)*100)) <= 35,
              timeOK: delta !== null && Math.abs(delta) <= Math.max(0.085, beat * 0.18)};
    });
    const offsets = rows.filter(x => x.pitchOK && x.target.level > 0 && x.hit.level > 0)
      .map(x => ({row:x, db:20*Math.log10(x.hit.level/x.target.level)}));
    if (offsets.length >= 3) {
      const sorted = offsets.map(x => x.db).sort((a,b) => a-b);
      const center = (sorted[Math.floor((sorted.length-1)/2)]+sorted[Math.floor(sorted.length/2)])/2;
      for (const x of offsets) x.row.accent = x.db-center;
    }
    const intervals=rows.slice(1).map((right,i)=>{
      const left=rows[i];
      return {index:right.index,expected:right.target.midi-left.target.midi,
        heard:left.hit && right.hit ? Math.round(right.hit.pitch)-Math.round(left.hit.pitch) : null};
    });
    const intervalScore=intervals.length ? Math.round(100*intervals.filter(x=>x.heard===x.expected).length/(intervals.length+best.extras)) : null;
    return {rows, intervals, intervalScore, extras:best.extras, pitch:Math.round(100*rows.filter(x=>x.pitchOK).length/(n+best.extras)),
            rhythm:n < 2 ? null : Math.round(100*rows.slice(1).filter(x=>x.timeOK).length/(n-1+best.extras))};
  }

  function meetsGoal(a, lesson, focus, target) {
    if (Math.floor((a.pitch+(a.rhythm ?? a.pitch))/2)<target) return false;
    if (focus==="pitch") return a.pitch>=target;
    if (focus==="rhythm") return (a.rhythm ?? 0)>=target;
    if (focus==="ear") return (a.intervalScore ?? 0)>=target;
    if (lesson.notes.filter(n=>n.level>0).length<3) return true;
    const accents=a.rows.map(r=>r.accent).filter(Number.isFinite);
    return accents.length>=3 && accents.every(v=>Math.abs(v)<4);
  }

  function recordingBytes(encoded) {
    if(typeof encoded!=="string" || encoded.length<24 || encoded.length>699052) return null;
    try {
      const binary=atob(encoded);
      if(binary.length<16 || binary.length>524288 || binary.slice(4,8)!=="ftyp") return null;
      return Uint8Array.from(binary,c=>c.charCodeAt(0));
    } catch { return null; }
  }
  async function verifiedRecording(encoded,id) {
    const bytes=recordingBytes(encoded);
    if(!bytes || !globalThis.crypto?.subtle) throw new Error("Invalid recording");
    const digest=new Uint8Array(await globalThis.crypto.subtle.digest("SHA-256",bytes));
    if(Array.from(digest,b=>b.toString(16).padStart(2,"0")).join("")!==id) throw new Error("Invalid recording");
    return bytes;
  }

  function validate(p) {
    const words = (v, max, empty=false) => v && ["en","zh","ko"].every(k => typeof v[k] === "string" && v[k].length <= max && (empty || v[k].trim()));
    const id = s => typeof s === "string" && /^[\p{L}\p{N}_.-]{1,120}$/u.test(s);
    const between = (n,a,b) => Number.isFinite(n) && n >= a && n <= b;
    if (!p || ![1,2].includes(p.version) || !id(p.courseID) || !words(p.title,100) || !words(p.teacher?.name,80) ||
        !id(p.teacher.id) || !words(p.teacher.cue,400,true) || !["pitch","rhythm","expression","ear"].includes(p.teacher.focus) ||
        (p.practiceStyle!=null && !["guided","echo"].includes(p.practiceStyle)) ||
        (p.masteryTarget!=null && (!Number.isInteger(p.masteryTarget) || !between(p.masteryTarget,65,100))) ||
        !Number.isInteger(p.teacher.retryPercent) || !between(p.teacher.retryPercent,55,95) ||
        (p.assignmentNote != null && (typeof p.assignmentNote !== "string" || p.assignmentNote.length > 500)) ||
        (p.chordSequence != null && (!Array.isArray(p.chordSequence) || !between(p.chordSequence.length,2,16) ||
          !p.chordSequence.every(x=>["C","G","D","Am","Em","A","E","Dm"].includes(x)))) ||
        !Array.isArray(p.lessons) || !between(p.lessons.length,1,32) || new Set(p.lessons.map(x=>x?.id)).size !== p.lessons.length) return false;
    const clips=p.recordings ?? {};
    if(typeof clips!=="object" || Array.isArray(clips))return false;
    const refs=new Set(p.lessons.map(l=>l?.recordingID).filter(v=>v!=null)), keys=Object.keys(clips);
    if(keys.length!==refs.size || keys.length>32 || !keys.every(k=>/^[a-f0-9]{64}$/.test(k) && refs.has(k) && recordingBytes(clips[k])))return false;
    return p.lessons.every(l => l && id(l.id) && words(l.title,100) && words(l.instruction,600,true) && Number.isInteger(l.bpm) &&
      between(l.bpm,40,160) && Array.isArray(l.notes) && between(l.notes.length,2,64) && l.notes[0]?.beat === 0 &&
      (l.notes.at(-1)?.beat + 1) * 60 / l.bpm <= 95 && l.notes.every((v,i) => v && between(v.midi,36,88) && Number.isInteger(v.midi) &&
        Number.isFinite(v.beat) && (!i || v.beat > l.notes[i-1].beat) && (v.level == null || between(v.level,Number.MIN_VALUE,4))));
  }
  return {Tracker, assess, noteName, frequency, validate, meetsGoal, verifiedRecording};
})();
if (typeof module !== "undefined" && module.exports) module.exports = GuitarEar;
