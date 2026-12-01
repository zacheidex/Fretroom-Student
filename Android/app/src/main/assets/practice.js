"use strict";
(()=>{
 const $=id=>document.getElementById(id),native=()=>window.FretroomNative;
 const text=(id,value)=>{$(id).textContent=value;};
 const time=value=>`${Math.floor(Math.max(0,value)/60)}:${Math.floor(Math.max(0,value)%60).toString().padStart(2,"0")}`;
 const get=(key,fallback)=>{try{return localStorage.getItem(key)||fallback;}catch{return fallback;}};
 const save=(key,value)=>{try{localStorage.setItem(key,value);}catch{}};
 const lessons={
  pima:{fingers:["P","I","M","A"],strings:[6,3,2,1],sub:4,tip:"Play strings 6, 3, 2, 1. Let the notes overlap."},
  pami:{fingers:["P","A","M","I"],strings:[6,1,2,3],sub:4,tip:"Play strings 6, 1, 2, 3. Repeat without a gap."},
  pimami:{fingers:["P","I","M","A","M","I"],strings:[6,3,2,1,2,3],sub:3,tip:"Play strings 6, 3, 2, 1, 2, 3. Three notes per beat; two beats per pattern."},
  tremolo:{fingers:["P","A","M","I"],strings:[6,1,1,1],sub:4,tip:"P plays the bass. A, M and I each pluck the same first string. Start at 30–40 BPM."}
 };
 const teacherIds = Object.keys(window.RomanceExample.teachers);
 let pattern=get("fretroom.live.pattern","pima"),bpm=Math.max(30,Math.min(120,Number(get("fretroom.live.bpm","60"))||60));if(!lessons[pattern])pattern="pima";
 let tab="practice",mode="",pending=false,recordSaving=false,last=null,countIn=2,flashTimer,noticeTimer;
 let takes=[],selected="",playing=false,speed=1,position=0,seeking=false,reviewing=null;
 const sampleId = "romance-example";
 const sample = window.RomanceExample;
 const reviews = new Map();
 let available = new Map();
 const reviewKey = (id, teacherId) => "fretroom.review." + id + "." + teacherId;
 const frequencies=[82.40689,110,146.83238,195.99772,246.94165,329.62756],notes=["E2","A2","D3","G3","B3","E4"];
 let target=-1,pitchHistory=[],emptyPitches=0;
 function controls(){
  const busy=!!mode||pending;
  for(const id of ["pattern","tempo","slower","faster","hear","start","metronome"])$(id).disabled=busy;
  $("exampleStatus").hidden=mode!=="example";
  $("stop").hidden=mode!=="practice";$("stop").disabled=pending;
  $("record").disabled=recordSaving||pending||(busy&&mode!=="record");$("record").classList.toggle("recording",mode==="record");
  $("record").innerHTML=mode==="record"?'<span class="record-dot"></span>Stop & save':'<span class="record-dot"></span>Record';
  $("tune").disabled=pending||(busy&&mode!=="tuner");text("tune",mode==="tuner"?"Stop tuner":"Start tuner");
  for(const id of ["takes","play","save","share","seek","speed"])$(id).disabled=busy||recordSaving||!selected;
  $("tryExample").disabled = busy || recordSaving;
  $("exports").hidden = selected === sampleId;
  const take = takes.find(item => item.id === selected);
  const tooShort = take && take.duration < 2;
  const complete = available.size === teacherIds.length;
  $("analyze").disabled = busy || recordSaving || !selected || tooShort || (!!reviewing && !complete);
  $("retryReview").hidden = ![...available.values()].some(entry => entry.result.coach.availability);
  $("retryReview").disabled = !!reviewing || busy || recordSaving;
  let action = available.size ? "Get remaining feedback" : "Review with all teachers";
  if (reviewing === selected && selected) action = "Reviewing…";
  if (complete) action = "View teacher feedback";
  text("analyze", action);
 }
 function renderLesson(){
  const l=lessons[pattern];$("pattern").value=pattern;$("tempo").value=bpm;text("targetBpm",bpm);text("patternTip",l.tip);
  $("fingers").replaceChildren(...l.fingers.map((finger,i)=>{const e=document.createElement("div");e.className="finger";const strong=document.createElement("strong"),span=document.createElement("span");strong.textContent=finger;span.textContent="String "+l.strings[i];e.append(strong,span);return e;}));
  text("subdivision",`${l.sub} plucks per beat${pattern==="pimami"?" · 2 beats per pattern":""}`);
  $("metronomeRow").hidden = pattern !== "tremolo";
  $("metronome").checked = get("fretroom.tremolo.click","off") === "on";
  save("fretroom.live.pattern",pattern);save("fretroom.live.bpm",String(bpm));controls();
 }
 function notify(message){text("notice",message);$("notice").hidden=false;clearTimeout(noticeTimer);noticeTimer=setTimeout(()=>$("notice").hidden=true,7000);}
 function level(id,rms){$(id).style.width=Math.min(100,Math.max(0,(20*Math.log10(Math.max(.00001,rms))+65)/55*100))+"%";}
 function start(next){
  if(mode||pending||recordSaving)return;if(!native()){notify("Open the Android app to use the microphone.");return;}
  mode=next;pending=true;$("notice").hidden=true;playing=false;
  if(next==="practice"){
   last=null;$("live").hidden=false;text("mode","Microphone");text("guidance","Stay quiet for 2 seconds");text("liveNumber","—");text("spread","—");text("plucks","0");text("remaining","0:30");$("pluckLight").classList.remove("hit");
   native().start(pattern,bpm,false,pattern === "tremolo" && $("metronome").checked);setTimeout(()=>$("live").scrollIntoView({block:"nearest",behavior:"smooth"}),80);
  }else if(next==="example"){$("live").hidden=true;native().start(pattern,bpm,true,false);}
  else if(next==="record"){text("recordTime","0:00");text("recordStatus","Opening microphone…");native().record();}
  else{resetTuner();text("tunerStatus","Listening…");native().tune();}
  controls();
 }
 function stop(){if(mode==="record"){recordSaving=true;text("recordStatus","Saving…");}native()?.stop();controls();}
 function finish(){
  if(mode==="practice"){
   text("mode","Practice finished");text("guidance",last&&last.count>=8?"Timing estimate":"Not enough clear plucks. Try closer to the guitar.");
   if(last&&last.count>=8){text("liveNumber",Math.round(last.overallTempo));text("spread",Math.round(last.overallSpread)+" ms");}
   $("levelFill").style.width="0%";$("pluckLight").classList.remove("hit");
  }
  if(mode==="tuner"){resetTuner();text("tunerStatus","Ready");}
  if(mode==="record"){$("recordLevel").style.width="0%";}
  mode="";pending=false;controls();
 }
 function selectTab(next){
  if(next===tab)return;if(mode||pending)stop();else native()?.stopTakePlayback();
  tab=next;for(const name of ["practice","record","tuner"])$(name+"Tab").hidden=name!==next;
  for(const button of document.querySelectorAll("nav button")){if(button.dataset.tab===next)button.setAttribute("aria-current","page");else button.removeAttribute("aria-current");}
  text("headerLabel",next[0].toUpperCase()+next.slice(1));scrollTo(0,0);if(next==="record")native()?.takes();
 }
 function renderTakes(newSelected){
  const previous = selected;
  const isAvailable = id => id === sampleId || takes.some(take => take.id === id);
  if (newSelected && isAvailable(newSelected)) selected = newSelected;
  if (!isAvailable(selected)) selected = takes[0]?.id || "";
  $("takeCard").hidden = !selected;
  const options = takes.map((take, index) => {
   const date = new Date(take.created).toLocaleString(undefined, {month:"short", day:"numeric", hour:"numeric", minute:"2-digit"});
   return new Option(`Take ${takes.length - index} · ${date} · ${time(take.duration)}`, take.id);
  });
  options.push(new Option("Example · Spanish Romance", sampleId));
  $("takes").replaceChildren(...options);
  $("takes").value = selected;
  const take = takes.find(item => item.id === selected);
  const duration = selected === sampleId ? sample.duration : take?.duration || 0;
  text("takeDuration", time(duration));
  $("seek").max = duration || 1;
  if (selected !== previous) {
   position = 0;
   playing = false;
   seeking = false;
   $("seek").value = 0;
   text("playTime", "0:00");
   text("play", "▷");
   $("play").setAttribute("aria-label", "Play recording");
  }
  renderReview();
 }
 function getReview(teacher) {
  if (selected === sampleId) return {result:{...sample.facts, coach:sample.teachers[teacher]}, persisted:true};
  if (!selected) return null;
  const key = reviewKey(selected, teacher);
  if (!reviews.has(key)) {
   try {
    const saved = native()?.savedReview(selected, teacher) || localStorage.getItem(key);
    const stored = saved && JSON.parse(saved);
    reviews.set(key, stored?.coach ? {result:stored, persisted:true} : null);
   } catch {}
  }
  return reviews.get(key);
 }
 function keepReview(id, teacherId, result, persisted) {
  // The phone does not display the waveform or raw note/onset arrays. Save only
  // the review and measurements used by this screen to conserve WebView storage.
  const compact = {
   coach:result.coach, summary:result.summary, moments:result.moments, status:result.status, recording:result.recording,
   melody:{status:result.melody?.status, transposition_semitones:result.melody?.transposition_semitones,
    matched_notes:result.melody?.matched_notes, reference_notes:result.melody?.reference_notes},
   timing:{estimated_bpm:result.timing?.estimated_bpm, typical_gap_ms:result.timing?.typical_gap_ms}
  };
  const key = reviewKey(id, teacherId);
  if (!persisted && window.FretroomOnDeviceReviews && compact.coach?.source === "on-device") {
   persisted = native().saveMeasuredReview(id, teacherId, JSON.stringify(compact));
  }
  if (!persisted) {
   try {
    localStorage.setItem(key, JSON.stringify(compact));
    persisted = true;
   } catch {}
  }
  reviews.set(key, {result:compact, persisted});
 }
 function reveal(id) {
  if (tab === "record" && !document.hidden) {
   $(id).scrollIntoView({block:"start", behavior:"auto"});
  }
 }
 function element(tag, content) {
  const node = document.createElement(tag);
  node.textContent = content;
  return node;
 }
 function replayButton(moment) {
  const button = document.createElement("button");
  const label = moment.expected ? moment.detected + " / expected " + moment.expected : moment.label;
  button.textContent = `▷ ${moment.time.toFixed(1)} s · ${label}`;
  button.onclick = () => native()?.play(selected, Math.max(0, moment.time - 1), speed);
  return button;
 }
 function teacherCard(id, result, repeated) {
  const card = $("teacherCard").content.firstElementChild.cloneNode(true);
  const profile = sample.teachers[id];
  const coach = result.coach;
  card.dataset.teacher = id;
  card.querySelector("img").src = "portraits/" + id + ".jpg";
  card.querySelector("h4").textContent = profile.teacher_name;
  card.querySelector(".faculty-heading span").textContent = profile.teacher_focus;
  card.querySelector(".observation").textContent = repeated && coach.practice?.[1]
   ? coach.practice[1] : (coach.observation || result.summary);
  const point = coach.listening_point === undefined ? result.moments?.[0] : coach.listening_point;
  if (Number.isFinite(point?.time)) {
   card.querySelector(".moments").append(replayButton(point));
  }
  return card;
 }
 function renderCategories({melody, timing, recording, quiet, gap}) {
  const matched = melody.status === "recognized";
  const shifted = melody.transposition_semitones || 0;
  let accuracy = "The opening melody could not be matched confidently.";
  if (matched) {
   accuracy = melody.reference_notes > 0 && Number.isFinite(melody.matched_notes)
    ? `${melody.matched_notes} of ${melody.reference_notes} reference melody notes matched`
    : "Opening melody recognized";
   if (shifted) accuracy += ` with the reference shifted ${shifted > 0 ? "up" : "down"} ${Math.abs(shifted)} semitone${Math.abs(shifted) === 1 ? "" : "s"}`;
   accuracy += ".";
  }
  if (melody.status === "not_requested") accuracy = "On-device review measures timing. Check the melody notes by ear.";
  let rhythm = "Too few consistent attacks for a tempo estimate.";
  if (timing.estimated_bpm) {
   rhythm = `About ${timing.estimated_bpm} BPM assuming three plucks per beat.`;
   if (timing.typical_gap_ms) rhythm += ` Typical spacing was ${timing.typical_gap_ms} ms.`;
  }
  let tone = "Listening check · Replay a repeated melody note. Does the second attack have the same color as the first?";
  if (quiet) tone = "Too quiet to hear the attack clearly. Move the phone closer for the next take.";
  else if (recording?.clipped_percent >= 0.1) tone = "Some samples reached the recording limit. Move the phone back and listen again for each note’s attack.";
  const phrasing = gap ? `At ${gap.time.toFixed(1)} s there were ${gap.gap_ms} ms between detected attacks. Listen for an intended breath or a soft pluck.`
   : quiet ? "Record an audible phrase to check its ending." : "Listening check · Hear where the melody rises, settles and starts its next phrase.";
  const rows = [["Tone",tone],["Note accuracy",accuracy],["Rhythm",rhythm],["Phrasing",phrasing]];
  $("categories").replaceChildren(...rows.map(([name, insight]) => {
   const row = document.createElement("div");
   row.append(element("dt", name), element("dd", insight));
   return row;
  }));
 }
 function renderPlan({melody, timing, quiet, pitchSpot, gap}) {
  let steps;
  if (quiet || (!timing.estimated_bpm && melody.status !== "recognized")) {
   steps = [
    ["Set the level", "Play the loudest note of the phrase and move the phone until you can hear a clear attack on playback."],
    ["Record two bars", "Start at the opening. Count yourself in, then play slowly enough to hear each melody note."],
    ["Check the take", "Listen once for the melody above the accompaniment, then review the new recording."]
   ];
  } else {
   const coachId = pitchSpot ? "jun" : gap ? "theo" : melody.status === "recognized" ? "sora" : "maya";
   const guide = available.get(coachId)?.result.coach;
   const marker = pitchSpot || gap || guide?.listening_point;
   let listen = "Replay the opening two bars. Hum the melody once before picking up the guitar.";
   if (pitchSpot) listen = `Compare the detected ${pitchSpot.detected} with the expected ${pitchSpot.expected}. Sing both, then check the note on your guitar.`;
   else if (gap) listen = "Tap three subdivisions through the highlighted space. Decide where you want the next melody note to land.";
   else if (guide?.listening_point) listen = "Replay the marked transition, then sing the two melody notes back.";
   const exercise = guide?.practice?.[1] || "Play two bars with the melody alone, then add the accompaniment at the same pulse.";
   steps = [
    ["Listen · 30 sec", listen, marker],
    ["Isolate two bars · 2 min", exercise],
    ["Record again · 30 sec", "Play the same phrase with the accompaniment. Compare the two takes at the spot you practiced."]
   ];
  }
  $("exercisePlan").replaceChildren(...steps.map(([title, instruction, marker]) => {
   const item = document.createElement("li");
   item.append(element("strong", title), element("p", instruction));
   if (Number.isFinite(marker?.time)) {
    const controls = document.createElement("div");
    controls.className = "moments";
    controls.append(replayButton(marker));
    item.append(controls);
   }
   return item;
  }));
 }
 function renderReview(){
  available = new Map();
  for (const teacher of teacherIds) {
   const entry = getReview(teacher);
   if (entry) available.set(teacher, entry);
  }
  const count = available.size;
  $("feedback").hidden = count === 0;
  const duration = takes.find(take => take.id === selected)?.duration;
  let status = window.FretroomOnDeviceReviews ? "First 30 sec · on-device timing review" : "First 30 sec · same Wi-Fi as your computer";
  if (duration < 2) status = "Record at least 2 seconds for feedback.";
  if (count) {
   const persisted = [...available.values()].every(entry => entry.persisted);
   status = count + " of 4 reviews " + (persisted ? "saved on this phone" : "available this session");
  }
  if (selected === sampleId) status = "24 sec · Alisa Gladyseva · offline example";
  if (reviewing && reviewing === selected) status = "Reviewing the opening…";
  text("analysisStatus", status);
  controls();
  if (!count) { $("teacherCards").replaceChildren(); return; }
  const results = [...available.values()].map(entry => entry.result);
  // A take can have a mixture of reviews saved by older and newer app versions.
  const mergeFacts = field => Object.fromEntries(results.flatMap(result =>
   Object.entries(result[field] || {}).filter(([, value]) => value != null)));
  const melody = mergeFacts("melody"), timing = mergeFacts("timing");
  const quiet = results.some(r => r.status === "too_quiet" || r.summary?.startsWith("The recording is too quiet"));
  const moments = results.flatMap(r => r.moments || []).filter(m => Number.isFinite(m.time));
  const gap = moments.filter(m => m.gap_ms > 0).sort((a,b) => b.gap_ms - a.gap_ms)[0];
  const pitchSpot = moments.find(m => m.expected && m.detected);
  const facts = {melody, timing, recording:mergeFacts("recording"), quiet, gap, pitchSpot};
  text("reviewFacts", selected === sampleId ? "Spanish Romance · example opening" : "Spanish Romance · your opening");
  const observation = results[0].coach.observation;
  const shared = count > 1 && results.every(result => result.coach.observation === observation) && observation;
  $("sharedObservation").hidden = !shared;
  text("sharedObservation", shared || "");
  renderCategories(facts);
  renderPlan(facts);
  $("teacherCards").replaceChildren(...[...available].map(([id, entry]) => teacherCard(id, entry.result, shared)));
  const more = $("teacherExercises");
  more.replaceChildren(...results.map(result => {
   const coach = result.coach;
   const details = document.createElement("details");
   const steps = document.createElement("ol");
   steps.append(...(coach.practice || []).map(step => element("li", step)));
   details.append(element("summary", coach.teacher_name), steps);
   if (coach.caveat) details.append(element("p", coach.caveat));
   return details;
  }));
  const availability = results.find(r => r.coach.availability)?.coach.availability;
  $("reviewAvailability").hidden = !availability;
  text("reviewAvailability", availability || "");

 }
 function resetTuner(){pitchHistory=[];emptyPitches=0;text("tunerNote","—");text("tunerHz","Pluck one open string");$("needle").hidden=true;$("tunerNote").classList.remove("in-tune");}
 function renderStrings(){
  $("tuningStrings").replaceChildren(...[-1,0,1,2,3,4,5].map(i=>{const e=document.createElement("button");e.className=i===target?"selected":"";e.setAttribute("aria-pressed",String(i===target));
   e.setAttribute("aria-label",i<0?"Automatic string selection":`String ${6-i}, ${notes[i]}`);e.textContent=i<0?"Auto":notes[i][0];
   if(i>=0){const small=document.createElement("small");small.textContent=6-i;e.append(small);}e.onclick=()=>{target=i;resetTuner();renderStrings();};return e;}));
  text("tunerTarget",target<0?"Standard tuning · Auto":`String ${6-target} · ${notes[target]} · ${frequencies[target].toFixed(1)} Hz`);
 }
 function pitch(e){
  if(!e.hz||e.clarity<.85){if(++emptyPitches>=3){resetTuner();text("tunerStatus","Pluck one string");}return;}
  emptyPitches=0;
  if(pitchHistory.length&&Math.abs(1200*Math.log2(e.hz/pitchHistory[pitchHistory.length-1]))>35)pitchHistory=[];
  pitchHistory.push(e.hz);if(pitchHistory.length>3)pitchHistory.shift();if(pitchHistory.length<3)return;
  const hz=[...pitchHistory].sort((a,b)=>a-b)[1];let index=target;
  if(index<0)index=frequencies.reduce((best,f,i)=>Math.abs(Math.log2(hz/f))<Math.abs(Math.log2(hz/frequencies[best]))?i:best,0);
  const cents=1200*Math.log2(hz/frequencies[index]),rounded=Math.round(cents),inTune=Math.abs(cents)<=5;
  text("tunerNote",notes[index]);text("tunerHz",hz.toFixed(1)+" Hz");$("tunerNote").classList.toggle("in-tune",inTune);
  if(Math.abs(cents)>100){$("needle").hidden=true;text("tunerStatus",`Check string ${6-index} · target ${notes[index]}`);return;}
  $("needle").hidden=false;$("needle").style.left=(50+Math.max(-50,Math.min(50,cents)))+"%";
  text("tunerStatus",inTune?"In tune":`${Math.abs(rounded)}¢ ${cents<0?"flat · tighten slightly":"sharp · loosen slightly"}`);
 }
 window.Fretroom={event(e){
  if(e.type==="started"){pending=false;mode=e.mode;countIn=e.countIn;controls();if(mode==="practice" && e.metronome)text("mode","Listening · metronome on");if(mode==="record")text("recordStatus","Recording…");return;}
  if(e.type==="stopped"){finish();return;}
  if(e.type==="notice"){notify(e.message);recordSaving=false;controls();return;}
  if(e.type==="error"){recordSaving=false;if(mode==="record")text("recordStatus","Recording interrupted");notify(e.message);finish();return;}
  if(e.type==="recordEnded"){
   if ($("recordStatus").textContent === "Saving…") text("recordStatus","No audio captured");
   recordSaving=false;controls();return;
  }
  if(e.type==="takes"){takes=e.takes;if(e.selected){recordSaving=false;text("recordStatus","Recording saved");}renderTakes(e.selected);if(e.selected)reveal("takeCard");return;}
  if(e.type==="playback"){if(e.id===selected){playing=e.playing;text("play",playing?"Ⅱ":"▷");$("play").setAttribute("aria-label",playing?"Pause recording":"Play recording");if(Number.isFinite(e.position)&&!seeking){position=e.position;$("seek").value=position;text("playTime",time(position));}}return;}
  if(e.type==="analysisStarted"){reviewing=e.id;renderReview();controls();return;}
  if(e.type==="localMeasurements"){
   const result=window.roomLocalReview(e.take,e.teachers);
   e={type:"analysis",id:e.id,result,persisted:{}};
  }
  if(e.type==="analysis"){
   for (const [teacher, coach] of Object.entries(e.result.coaches)) {
    keepReview(e.id, teacher, {...e.result, coach}, e.persisted[teacher]);
   }
   reviewing = null;
   renderReview();
   if (!mode && selected === e.id) reveal("feedback");
   return;
  }
  if(e.type==="analysisError"){reviewing=null;renderReview();if(e.id===selected)text("analysisStatus",e.message);return;}
  if(e.type==="pitch"){if(mode==="tuner")pitch(e);return;}
  if(e.type==="level"){if(mode==="record"){text("recordTime",time(e.seconds));level("recordLevel",e.rms);text("recordStatus",e.peak>.995?"Input too loud · move phone back":"Recording…");}return;}
  if(e.type!=="frame"||mode!=="practice")return;
  level("levelFill",e.rms);last=e;
  if (e.seconds < countIn) {
   text("guidance", e.seconds < 2 ? `Stay quiet · ${Math.ceil(2 - e.seconds)} sec`
    : `Count in · ${Math.ceil((countIn - e.seconds) * bpm / 60)}`);
   return;
  }
  text("remaining",time(Math.ceil(Math.max(0,30-e.seconds+countIn))));text("plucks",e.count);
  if(e.onset){$("pluckLight").classList.add("hit");clearTimeout(flashTimer);flashTimer=setTimeout(()=>$("pluckLight").classList.remove("hit"),90);}
  if(!e.ready){text("liveNumber","—");text("spread","—");text("guidance",e.sincePluck>2?"Play the pattern":"Listening…");return;}
  text("liveNumber",Math.round(e.tempo));text("spread",Math.round(e.spreadMs)+" ms");
  const gap=60000/bpm/lessons[pattern].sub;
  text("guidance",e.peak>.995?"Input too loud · move phone back":e.spreadMs>gap*.18?"Uneven spacing":e.tempo>bpm*1.06?"Faster than target":e.tempo<bpm*.94?"Slower than target":"Even spacing");
 }};
 $("pattern").onchange=()=>{pattern=$("pattern").value;renderLesson();};$("tempo").oninput=()=>{bpm=Number($("tempo").value);renderLesson();};
 for(const [id,delta] of [["slower",-5],["faster",5]])$(id).onclick=()=>{bpm=Math.max(30,Math.min(120,bpm+delta));renderLesson();};
 $("metronome").onchange = () => save("fretroom.tremolo.click", $("metronome").checked ? "on" : "off");
 $("hear").onclick=()=>start("example");$("start").onclick=()=>start("practice");$("stopExample").onclick=stop;$("stop").onclick=stop;
 $("record").onclick=()=>mode==="record"?stop():start("record");$("tune").onclick=()=>mode==="tuner"?stop():start("tuner");
 for(const button of document.querySelectorAll("nav button"))button.onclick=()=>selectTab(button.dataset.tab);
 function chooseTake(id) {
  native()?.stopTakePlayback();
  renderTakes(id);
 }
 $("takes").onchange = () => chooseTake($("takes").value);
 $("tryExample").onclick = () => {
  chooseTake(sampleId);
  reveal("takeCard");
 };
 $("play").onclick=()=>native()?.play(selected,playing?-1:position,speed);
 $("seek").oninput=()=>{position=Number($("seek").value);text("playTime",time(position));};$("seek").onchange=()=>{seeking=false;native()?.seek(position);};$("seek").onpointerdown=()=>{seeking=true;};$("seek").onpointercancel=()=>{seeking=false;};
 $("speed").onclick=()=>{speed=speed===1?.75:1;text("speed",speed===1?"1×":"¾×");if(playing)native()?.play(selected,position,speed);};
 $("save").onclick=()=>native()?.save(selected);$("share").onclick=()=>native()?.shareTake(selected);
 function requestReview(retry = false) {
  if (!selected || selected === sampleId || reviewing || !native()) return;
  const requested = teacherIds.filter(id => retry ? available.get(id)?.result.coach.availability : !available.has(id));
  if (!requested.length) return;
  reviewing = selected;
  renderReview();
  native().analyze(selected, requested.join(","));
 }
 $("analyze").onclick = () => available.size === teacherIds.length ? reveal("feedback") : requestReview();
 $("retryReview").onclick = () => requestReview(true);
 for (const button of document.querySelectorAll("[data-jump]")) button.onclick = () => reveal(button.dataset.jump);
 renderLesson();renderStrings();renderReview();controls();
})();
