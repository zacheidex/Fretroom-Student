"use strict";
const RoomMedian = values => {
 if (!values.length) return 0;
 const sorted = [...values].sort((a,b)=>a-b);
 return (sorted[(sorted.length-1)>>1]+sorted[sorted.length>>1])/2;
};
window.GuitarStudio = (() => {
 const teachers = {
  classical:{name:"Jun Park", subject:"Classical guitar", focus:"Melody, balance & phrasing", portrait:"jun",
   sample:"romance-example", title:"Spanish Romance", duration:24},
  metal:{name:"Rin Vale", subject:"Metal guitar", focus:"Picking, articulation & time", portrait:"metal",
   sample:"metal-example", title:"Sixteenth-note riff", duration:6}
 };
 // Technique cues represent assignments. They are never presented as audio diagnoses.
 const drills = {
  classical:[
   [/tremolo/i,"Even out the tremolo","On one chord, play P–A–M–I four times. Keep the melody ringing across the thumb stroke."],
   [/voic|balance|melody|bring out/i,"Bring out the melody","Play the top voice alone, then add the bass at half its volume. Record both versions."],
   [/shift|position|slur|legato|hammer|pull.off/i,"Connect the change","Play just the two notes across the change. Let the first ring until the second speaks."],
   [/arpeggio|p[– -]?i[– -]?m[– -]?a|right.hand|fingerpick/i,"Even out the arpeggio","Hold one chord and cycle P–I–M–A. Accent a different finger each time, then remove the accents."],
   [/rubato|phrasing|breath|cadence/i,"Shape the phrase ending","Play the phrase twice. Keep one pulse steady, then choose exactly where to lengthen a note."]
  ],
  metal:[
   [/palm.?mut|chug/i,"Control the mute","Play four short low-string chugs followed by four open attacks. Keep the pick motion and pulse the same."],
   [/gallop|triplet/i,"Group the gallop","Alternate one long and two short attacks on a muted string. Rest for one beat between groups."],
   [/cross|string.skip|outside|inside/i,"Isolate the string change","Loop the last two picks before the string change and the first two after it. Reverse the starting stroke."],
   [/down.?pick/i,"Repeat the downstroke","Play four downstrokes, rest for a beat, then repeat. Keep the relaxed motion identical on every restart."],
   [/alternate|picking|sixteenth|16th|speed/i,"Even out alternate picking","Play four down-up pairs on one string. Accent only the first attack, then move the pattern to two strings."]
  ]
 };
 for(const key of ["barre","reach"]){
  const drill=window.TeacherExercises?.[key];
  if(drill)for(const style of drill.styles)drills[style].unshift([new RegExp(drill.keywords,"i"),drill.title,drill.isolate]);
 }
 function context(style,raw) {
  const lines=raw.split(/[\n;]+/).map(s=>s.replace(/^\s*[-*#]+\s*/, "").trim()).filter(Boolean);
  const focus=lines.find(s=>/^(focus|goal|priority)\s*:/i.test(s)) || lines.find(s=>drills[style].some(([re])=>re.test(s))) || lines[0] || "";
  const ordered=[focus,...lines.filter(l=>l!==focus)];
  let drill;
  for(const line of ordered){
   drill=drills[style].find(([re])=>re.test(line) && !new RegExp("(?:avoid|skip|no|ignore)\\s+(?:the\\s+)?(?:"+re.source+")","i").test(line));
   if(drill)break;
  }
  const match=ordered.join(" ").match(/\b(\d{2,3})\s*bpm\b/i), tempo=match?Number(match[1]):0;
  const passage=ordered.join(" ").match(/\b(?:bars?|measures?|mm\.)\s*\d{1,3}(?:\s*(?:[-–—]|to|through|and)\s*\d{1,3})?\b/i);
  const assigned=lines.find(line=>/^(exercise|assignment|drill)\s*:/i.test(line));
  const subdivision=/sixteenth|16th|four (?:notes|plucks|attacks) per beat/i.test(raw)?4:
   /triplets?|three (?:notes|plucks|attacks) per beat/i.test(raw)?3:/eighth|8th/i.test(raw)?2:0;
  return {assigned:assigned?.replace(/^[^:]+:\s*/,"").slice(0,500),subdivision,cue:focus.replace(/^(focus|goal|priority)\s*:\s*/i,"").slice(0,320),drill,tempo:tempo>=20&&tempo<=320?tempo:0,passage:passage?.[0]||""};
 }
 function levels(pcm,rate){
  const count=Math.ceil(pcm.length*100/rate), values=[];
  for(let i=0;i<count;i++){
   const start=Math.round(i*rate/100),end=Math.min(pcm.length,Math.round((i+1)*rate/100));
   let energy=0;for(let j=start;j<end;j++)energy+=pcm[j]*pcm[j];
   values.push(Math.sqrt(energy/Math.max(1,end-start)));
  }
  return values;
 }
 // Pick peaks in positive log-spectral change after the whole opening is available.
 // Suppress peaks close in time and small changes within an already ringing note.
 function offlineAttacks(novelty){
  const {values,first,step}=novelty;
  if(values.length<3)return [];
  const sorted=[...values].sort((a,b)=>a-b);
  const threshold=Math.max(.0003,.12*sorted[Math.floor((sorted.length-1)*.95)]);
  const peaks=[];
  for(let i=1;i<values.length-1;i++){
   const v=values[i];if(v<=values[i-1] || v<values[i+1])continue;
   const local=RoomMedian(values.slice(Math.max(0,i-9),i+10));
   if(v<local*1.4+threshold)continue;
   let left=v,right=v;
   for(let j=i-1;j>=0 && values[j]<=v && v-left<threshold;j--)left=Math.min(left,values[j]);
   for(let j=i+1;j<values.length && values[j]<=v && v-right<threshold;j++)right=Math.min(right,values[j]);
   if(v-Math.max(left,right)>=threshold)peaks.push(i);
  }
  const kept=[],distance=Math.max(1,Math.floor(.067/step)),blocked=new Uint8Array(values.length);
  for(const i of peaks.sort((a,b)=>values[b]-values[a])){
   if(blocked[i])continue;
   kept.push(first+step*i);blocked.fill(1,Math.max(0,i-distance+1),i+distance);
  }
  return kept.sort((a,b)=>a-b);
 }
 function pluckTimes(take) {
  const duration=Math.min(30,take.duration);
  if(take.novelty && take.tonalFraction>=.35)return offlineAttacks(take.novelty);
  return (take.hits||[]).filter((t,i,a)=>Number.isFinite(t)&&t>=0&&t<=duration&&(!i||t>a[i-1]));
 }
 function timing(take){
  const hits=pluckTimes(take), duration=Math.min(take.duration,30);
  const gaps=hits.slice(1).map((t,i)=>({s:hits[i],gap:t-hits[i]}));
  const mid=RoomMedian(gaps.map(g=>g.gap)), mad=RoomMedian(gaps.map(g=>Math.abs(g.gap-mid)));
  const typical=hits.length>=6 && mid>=.075 && mid<=2;
  const long=typical?gaps.filter(g=>g.s>=.5 && g.s+g.gap<=duration-.25 && g.gap>Math.max(mid*1.65,mid+3*mad,mid+.12)).sort((a,b)=>b.gap-a.gap)[0]:null;
  const strengths=[],decays=[],levels=take.levels||[];
  for(let i=0;i<hits.length-1;i++){
   const start=Math.round(hits[i]*100), end=Math.round(hits[i+1]*100),span=end-start;
   if(span<9 || span>65 || end>levels.length)continue;
   const early=Math.max(...levels.slice(start,start+Math.min(9,Math.floor(span*.55))));
   const tail=RoomMedian(levels.slice(start+Math.ceil(span*.72),end-1));
   if(early<.002)continue;
   strengths.push(20*Math.log10(early));decays.push(20*Math.log10(early/Math.max(tail,.0001)));
  }
  strengths.sort((a,b)=>a-b);
  const enough=strengths.length>=6;
  const dynamics=enough?Math.round(strengths[Math.floor((strengths.length-1)*.9)]-strengths[Math.floor((strengths.length-1)*.1)]):null;
  return {duration,hits:hits.length,dynamics,decay:enough?Math.round(RoomMedian(decays)):null,mid:typical?Math.round(mid*1000):0,spread:typical?Math.round(mad*1000):0,
   marker:long?{time:long.s,gap:Math.round(long.gap*1000)}:null,quiet:take.rms<.0006,clipped:take.clipFraction>=.005};
 }
 function review(style, m, raw, reference) {
  const metal=style==="metal", ctx=context(style,raw);
  const rows=[], plan=[];
  const studioGap=reference?.moments?.find(p=>p.gap_ms>0 && Number.isFinite(p.time));
  let title, observation, marker=studioGap?{time:studioGap.time,gap:studioGap.gap_ms}:m.marker;
  if(m.quiet){
   title="Too quiet to review"; observation="The opening has too little signal to assess attacks. Play the clip back and check whether the guitar is audible.";
   plan.push(["Set the input level","Place the phone about a forearm’s length from the guitar or amp. Play four clear notes and record again."]);
  }else if(!m.mid){
   title="Attacks were hard to separate"; observation=`Detected ${m.hits} distinct attacks in ${m.duration.toFixed(1)} seconds. Sustained chords, distortion or room sound can obscure pick attacks.`;
   plan.push(["Make a comparison take",metal?"Record one bar on a single muted string, then repeat with your usual gain. Compare which attacks you can hear.":"Record one bar of melody alone, then add the accompaniment. Listen for the space between attacks."]);
  }else{
   title=marker?"Listen to the longer space":"Listen to the attack spacing";
   observation=marker?`At ${marker.time.toFixed(1)} s, the space between attacks was ${marker.gap} ms. Typical spacing was ${studioGap?(reference.timing?.typical_gap_ms||m.mid):m.mid} ms.`:
    `Across ${m.hits} detected attacks, the typical spacing was ${m.mid} ms. Half the measured intervals were within ${m.spread} ms of that spacing.`;
   rows.push(["Timing",`${m.hits} attacks · ${m.mid} ms typical spacing`]);
  }
  if(m.mid && ctx.subdivision && ctx.tempo){
   const target=Math.round(60000/(ctx.tempo*ctx.subdivision));
   rows.push(["Lesson tempo",`Your notes call for ${ctx.subdivision} attacks per beat at ${ctx.tempo} BPM (${target} ms apart). This take’s typical spacing was ${m.mid} ms.`]);
  }
  if(!m.quiet&&!m.clipped){
   if(!metal && m.dynamics!==null)rows.push(["Dynamics",`The middle 80% of measured attack levels span about ${m.dynamics} dB. Replay the phrase and listen for the notes you wanted to bring forward.`]);
   if(metal && m.decay!==null)rows.push(["Note endings",m.decay>0?`The level near the end of a note was typically ${m.decay} dB below the attack. Listen for which notes ring into the next pick.`:"The sound typically held its level into the next attack. Listen to how adjacent notes overlap."]);
  }
  if(m.clipped){rows.push(["Recording level","Repeated peaks reached the digital limit. Back the phone away and retake before judging tone."]);}
  if(reference?.melody?.status==="recognized")rows.push(["Melody",`${reference.melody.matched_notes} of ${reference.melody.reference_notes} reference notes matched the Spanish Romance opening.`]);
  if(!m.quiet){
   rows.push([metal?"Articulation":"Phrasing",metal?(marker?"Replay the gap. Does the mute end together with the picked rhythm, or was this a written rest?":"Listen for a clean end to each chug. Compare the muted attacks with the notes you let ring."):
    (marker?"Replay the gap and sing through it. Decide whether it gives the phrase the breath you intended.":"Sing the top line over playback. Can you still hear it when the bass enters?")]);
   const fallback=marker?(metal?["Isolate the rest","Loop the two attacks either side of the marked space. Count through the rest, mute, and re-enter on the same subdivision."]:["Shape the transition","Play from the note before the marked space into the next two notes. Try an even pulse, then choose how much time the phrase needs."]):metal?["Lock the riff to the pulse","Loop four attacks on the low string, accent the first, then repeat across the string change."]:
    ["Connect the phrase","Play the melody alone, then add the bass. Keep the length of the melody notes the same on both passes."];
   const [name,drill]=ctx.assigned?["Your assigned exercise",ctx.assigned]:ctx.drill?ctx.drill.slice(1):fallback;
   let instruction=drill;
   if(ctx.passage)instruction+=` Use ${ctx.passage}.`;
   if(ctx.tempo)instruction+=` Set the metronome to ${ctx.tempo} BPM.`;
   if(ctx.cue&&!ctx.drill&&!ctx.assigned)instruction+=` Use your lesson cue: “${ctx.cue}”.`;
   plan.push([name,instruction],["Record a second pass",marker?`Repeat the same passage and listen around ${marker.time.toFixed(1)} s in the first take. Decide which version better fits the phrase.`:"Play the same passage twice at the same tempo. Listen back for the detail you practiced."]);
  }
  const spot=reference?.melody?.check_spots?.[0];
  if(!metal && !m.quiet && spot){
   title="Replay the melody transition";marker={time:spot.time};
   observation=`At ${spot.time.toFixed(1)} s, the pitch model estimated ${spot.detected} where the opening suggests ${spot.expected}. Listen to the melody above the accompaniment.`;
  }
  return {title,observation,marker,rows,plan,cue:ctx.cue};
 }
 return {teachers,review,timing,levels,pluckTimes,context};
})();
