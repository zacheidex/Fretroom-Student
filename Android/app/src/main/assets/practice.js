"use strict";
(()=>{
 const $=id=>document.getElementById(id),native=()=>window.FretroomNative;
 const text=(id,value)=>{$(id).textContent=value;};
 const time=value=>`${Math.floor(Math.max(0,value)/60)}:${Math.floor(Math.max(0,value)%60).toString().padStart(2,"0")}`;
 const get=(key,fallback)=>{try{return localStorage.getItem(key)||fallback;}catch{return fallback;}};
 const save=(key,value)=>{try{localStorage.setItem(key,value);}catch{}};
 const lessons={
  alternate:{fingers:["↓","↑","↓","↑"],strings:[6,6,6,6],sub:4,tip:"Alternate down and up strokes on the open low E. Let each group begin on a downstroke."},
  pima:{fingers:["P","I","M","A"],strings:[6,3,2,1],sub:4,tip:"Play strings 6, 3, 2, 1. Let the notes overlap."},
  pami:{fingers:["P","A","M","I"],strings:[6,1,2,3],sub:4,tip:"Play strings 6, 1, 2, 3. Repeat without a gap."},
  pimami:{fingers:["P","I","M","A","M","I"],strings:[6,3,2,1,2,3],sub:3,tip:"Play strings 6, 3, 2, 1, 2, 3. Three notes per beat; two beats per pattern."},
  tremolo:{fingers:["P","A","M","I"],strings:[6,1,1,1],sub:4,tip:"P plays the bass. A, M and I each pluck the same first string. Start at 30–40 BPM."}
 };
 let style=native()?.preferredStyle?.() || get("fretroom.studio.style","classical");
 if(!Object.prototype.hasOwnProperty.call(GuitarStudio.teachers,style))style="classical";
 const teacher=()=>GuitarStudio.teachers[style];
 const measured=new Map(Object.entries(window.StudioExamples).map(([id,take])=>[id,GuitarStudio.timing(take)])), waiting=new Set(), errors=new Map();
 const listeningResults=new Map(), listeningMessages=new Map();
 const listeningQueue=[];
 $("romanceScore").checked=get("fretroom.matchRomance","yes")==="yes";
 const references=new Map();
 const isExample=id=>Object.prototype.hasOwnProperty.call(window.StudioExamples,id);
 let pattern=get("fretroom.live.pattern","pima"),bpm=Math.max(30,Math.min(120,Number(get("fretroom.live.bpm","60"))||60));if(!lessons[pattern])pattern="pima";
 let tab="practice",mode="",pending=false,recordSaving=false,last=null,countIn=2,flashTimer,noticeTimer;
 let revealAfter="";
 let takes=[],selected="",playing=false,speed=1,position=0,seeking=false,reviewing=null;
 const frequencies=[82.40689,110,146.83238,195.99772,246.94165,329.62756],notes=["E2","A2","D3","G3","B3","E4"];
 let target=-1,pitchHistory=[],emptyPitches=0;
 let pitchContext, referenceTone;
 function stopReference(){
  if(referenceTone){try{referenceTone.stop();}catch{} referenceTone=null;}
 }
 function midiNumber(name){
  const pitch=/^([A-G])([♯#♭b]?)([0-8])$/.exec(name);
  if(!pitch)return NaN;
  const diatonic={C:0,D:2,E:4,F:5,G:7,A:9,B:11};
  const accidental={"♯":1,"#":1,"♭":-1,"b":-1};
  return (Number(pitch[3])+1)*12+diatonic[pitch[1]]+(accidental[pitch[2]]||0);
 }
 async function hearTarget(name){
  const midi=midiNumber(name);
  if(!Number.isFinite(midi)||mode||pending||recordSaving)return;
  try{
   native()?.stopTakePlayback();stopReference();
   pitchContext ??= new (window.AudioContext||window.webkitAudioContext)();
   await pitchContext.resume();if(mode||pending||recordSaving)return;
   const tone=pitchContext.createOscillator(), gain=pitchContext.createGain(), now=pitchContext.currentTime;
   tone.type="triangle";tone.frequency.value=440*2**((midi-69)/12);
   gain.gain.setValueAtTime(.0001,now);gain.gain.exponentialRampToValueAtTime(.16,now+.015);gain.gain.exponentialRampToValueAtTime(.0001,now+.7);
   tone.connect(gain);gain.connect(pitchContext.destination);referenceTone=tone;
   tone.onended=()=>{tone.disconnect();gain.disconnect();if(referenceTone===tone)referenceTone=null;};
   tone.start(now);tone.stop(now+.72);
  }catch{notify("Couldn’t play the reference tone.");}
 }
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
  $("exports").hidden=isExample(selected);
  for(const b of document.querySelectorAll("[data-style]"))b.disabled=busy||recordSaving;
 }
 function renderLesson(){
  const l=lessons[pattern];$("pattern").value=pattern;$("tempo").value=bpm;text("targetBpm",bpm);text("patternTip",l.tip);
  $("fingers").replaceChildren(...l.fingers.map((finger,i)=>{const e=document.createElement("div");e.className="finger";const strong=document.createElement("strong"),span=document.createElement("span");strong.textContent=finger;span.textContent="String "+l.strings[i];e.append(strong,span);return e;}));
  text("subdivision",`${l.sub} plucks per beat${pattern==="pimami"?" · 2 beats per pattern":""}`);
  text("fingerLegend",pattern==="alternate"?"↓ Downstroke · ↑ Upstroke":"P = thumb · I = index · M = middle · A = ring. Use open strings.");
  $("metronomeRow").hidden = pattern!=="tremolo";
  $("metronome").checked = get("fretroom.tremolo.click","off") === "on";
  save("fretroom.live.pattern",pattern);save("fretroom.live.bpm",String(bpm));controls();
 }
 function notify(message){text("notice",message);$("notice").hidden=false;clearTimeout(noticeTimer);noticeTimer=setTimeout(()=>$("notice").hidden=true,7000);}
 function level(id,rms){$(id).style.width=Math.min(100,Math.max(0,(20*Math.log10(Math.max(.00001,rms))+65)/55*100))+"%";}
 function start(next){
  stopReference();
  if(mode||pending||recordSaving)return;if(!native()){notify("Open the Android app to use the microphone.");return;}
  mode=next;pending=true;$("notice").hidden=true;playing=false;
  if(next==="practice"){
   last=null;$("live").hidden=false;text("mode","Microphone");text("guidance","Stay quiet for 2 seconds");text("liveNumber","—");text("spread","—");text("plucks","0");text("remaining","0:30");$("pluckLight").classList.remove("hit");
   native().start(pattern,bpm,false,pattern==="tremolo" && $("metronome").checked);setTimeout(()=>$("live").scrollIntoView({block:"nearest",behavior:"smooth"}),80);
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
  text("headerLabel",next==="record"?"Student studio":next[0].toUpperCase()+next.slice(1));scrollTo(0,0);if(next==="record")native()?.takes();
 }
 function renderTakes(newSelected){
  const previous = selected;
  const isAvailable = id => isExample(id) || takes.some(take => take.id === id);
  if (newSelected && isAvailable(newSelected)) selected = newSelected;
  if (!isAvailable(selected)) selected = takes[0]?.id || "";
  $("takeCard").hidden = !selected;
  const options = takes.map((take, index) => {
   const date = new Date(take.created).toLocaleString(undefined, {month:"short", day:"numeric", hour:"numeric", minute:"2-digit"});
   return new Option(`Take ${takes.length - index} · ${date} · ${time(take.duration)}`, take.id);
  });
  for(const t of Object.values(GuitarStudio.teachers))options.push(new Option("Example · "+t.title,t.sample));
  options.push(new Option("Example · Spanish Romance note correction","note-example"));
  $("takes").replaceChildren(...options);
  $("takes").value = selected;
  const take = takes.find(item => item.id === selected);
  const duration = take?.duration ?? measured.get(selected)?.duration ?? 0;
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
  renderReview();controls();if(tab==="record")measureSelected();
 }
 function element(tag,value){const e=document.createElement(tag);e.textContent=value;return e;}
 function reveal(id){if(tab==="record"&&!document.hidden)$(id).scrollIntoView({block:"nearest",behavior:"smooth"});}
 function key(s){return "fretroom.lesson."+s;}
 function lessonNotes(s){return native()?.readNotes?.(s) ?? get(key(s),"");}
 const library=window.TeacherExercises;
 let activeLesson=null;
 function profile(s){
  try{return JSON.parse(get("fretroom.teacher.profile."+s,"{}"))||{};}catch{return {};}
 }
 function lastPractice(s){return get("fretroom.teacher.last."+s,"");}
 function suggestedGoal(s,cue){
  for(const [id,drill] of Object.entries(library)){
   if(!drill.styles.includes(s))continue;
   const matched=new RegExp(drill.keywords,"i").exec(cue);
   if(matched && !/\b(avoid|skip|no|ignore|stop)\s+(the\s+)?$/i.test(cue.slice(0,matched.index)))return id;
  }
  return "";
 }
 function lessonBrief(s){
  const pref=profile(s), lesson={version:1};
  if(pref.revision){
   const notes=GuitarStudio.context(s,lessonNotes(s));
   const focus=pref.goal || suggestedGoal(s,notes.cue+" "+(notes.assigned||""));
   if(focus)lesson.goal=focus;
   if(notes.tempo)lesson.bpm=notes.tempo;
   if(pref.share && notes.cue)lesson.cue=Array.from(notes.cue).slice(0,320).join("");
  }
  if(lastPractice(s))lesson.last=lastPractice(s);
  return lesson;
 }
 function showLastPractice(){
  const recent=library[lastPractice(style)];text("lastLesson",recent?"Last practiced · "+recent.title:"");
  $("lastLesson").hidden=!recent;
 }
 function previewGoal(){
  const notes=GuitarStudio.context(style,$("lessonNotes").value), goal=$("lessonGoal").value||suggestedGoal(style,notes.cue+" "+(notes.assigned||""));
  const drill=library[goal];
  text("lessonPreview",drill?drill.title+" · "+drill.isolate:"");
  $("lessonPreview").hidden=!drill;
 }
 $("lessonGoal").onchange=previewGoal;$("lessonNotes").addEventListener("input",previewGoal);
 function setNotes(value){
  const old=profile(style),changed=lessonNotes(style)!==value || old.goal!==$("lessonGoal").value || old.share!==$("shareCue").checked;
  try{
   if(native()?.writeNotes){if(!native().writeNotes(style,value))throw Error();}
   else localStorage.setItem(key(style),value);
  }catch{text("notesStatus","Could not save these notes. Copy them before closing.");return;}
  const pref={goal:$("lessonGoal").value, share:$("shareCue").checked, revision:(old.revision||0)+(changed?1:0)};
  save("fretroom.teacher.profile."+style,JSON.stringify(pref));
  $("lessonNotes").value=value; text("notesBadge",value||pref.goal?"Saved":"");previewGoal();
  text("notesStatus","Lesson saved for "+teacher().name+".");renderReview();
 }
 function displayTeacher(){
  const t=teacher();
  text("teacherName",t.name);text("teacherFocus",t.focus);text("teacherSubject",t.subject+" · Digital twin");
  $("teacherPortrait").src=window.StudentMedia?.portraits[t.portrait] || "portraits/"+t.portrait+".jpg";
  $("teacherPortrait").alt=t.name+" playing guitar";
  for(const b of document.querySelectorAll("[data-style]"))b.setAttribute("aria-pressed",String(b.dataset.style===style));
  text("tryExample",style==="classical"?"Hear a note correction":"Try "+t.title);text("noteLabel","Lesson notes for "+t.name);
  $("lessonNotes").value=lessonNotes(style);$("lessonNotes").placeholder=style==="metal"?"e.g. Palm muting, bars 3–4 at 96 BPM.":"e.g. Bring out the melody in bars 5–8 at 72 BPM.";
  $("lessonGoal").replaceChildren(new Option("Choose from my lesson or take",""));
  for(const [id,drill] of Object.entries(library))if(drill.styles.includes(style))$("lessonGoal").add(new Option(drill.title,id));
  const pref=profile(style);
  $("lessonGoal").value=pref.goal||"";$("shareCue").checked=!!pref.share;previewGoal();showLastPractice();
  text("notesBadge",lessonNotes(style)||pref.goal?"Saved":"");text("notesStatus","Text or Markdown · stored on this device");
 }
 function savedReference(id){
  if(!references.has(id)){
   try{
    const saved=native()?.savedReview?.(id,"jun") || get("fretroom.reference."+id,"") || get("fretroom.review."+id+".jun","");
    const facts=saved && JSON.parse(saved);
    references.set(id,facts?.melody?.status==="recognized"?facts:null);
   }catch{references.set(id,null);}
  }
  return references.get(id);
 }
 function listeningMode(){return "listen-"+style+(style==="classical" && $("romanceScore").checked?"-romance":"");}
 function listeningKey(id,request){return "fretroom.listening.v2."+id+"."+request;}
 function connectedStudio(){return !window.FretroomOnDeviceReviews || !!window.studioConnected?.() || !!native()?.wifiStudioEnabled?.();}
 function cachedListening(key){
  if(listeningResults.has(key))return listeningResults.get(key);
  try{return JSON.parse(get(key,"null"));}catch{return null;}
 }
 function showStudioSetup(){
  const connected=connectedStudio();
  $("scoreOption").hidden=style!=="classical";
  $("connectStudio").hidden=connected || !native()?.enableWifiStudio;
  text("autoNotice",connected?"AI automatically reviews the first 30 seconds of new recordings and imports. Your studio can send that audio to OpenAI.":"Connect a studio for automatic AI feedback. Recordings stay here until you connect and request a review.");
 }
 function displayPlan(result,sample){
  const brief=lessonBrief(style);
  let plan=result?.practice_plan;
  if(sample && result?.status==="reviewed"){
   const id=brief.goal || (result.spots?.length?"transition":result.scratch?"attack":brief.last || (style==="metal"?"alternate":"voicing"));
   const drill=library[id];
   if(drill)plan={id,title:drill.title,play:drill.isolate,check:drill.check,bpm:brief.bpm,reason:brief.goal?"Lesson focus":"Example exercise"};
  }
  $("twinPlan").hidden=!plan;
  if(!plan)return;
  const stage=plan.stage==="apply"?"In the piece":"In isolation";
  const earlier=!sample && result.lesson_revision!==(profile(style).revision||0);
  text("planSource",(earlier?"Earlier lesson":plan.reason)+" · "+stage);
  text("planTitle",plan.title);
  text("planPlay",plan.play+(plan.bpm?" Lesson tempo: "+plan.bpm+" BPM.":""));text("planCheck",plan.check);
  const practiced=lastPractice(style)===plan.id;
  text("markPlan",practiced?"Practiced ✓":"Mark practiced");$("markPlan").setAttribute("aria-pressed",String(practiced));
  $("markPlan").onclick=()=>{save("fretroom.teacher.last."+style,practiced?"":plan.id);showLastPractice();displayPlan(result,sample);};
  const drillPattern=library[plan.id]?.pattern;
  $("launchPlan").hidden=!drillPattern;
  $("launchPlan").onclick=()=>{if(!lessons[drillPattern])return;pattern=drillPattern;
   if(plan.bpm>=30 && plan.bpm<=120)bpm=plan.bpm;
   selectTab("practice");renderLesson();};
 }
 function displayListening(){
  const sample=isExample(selected), key=listeningKey(selected,listeningMode());
  const result=sample?window.ListeningExamples?.[selected]:cachedListening(key);
  const message=listeningMessages.get(key);
  showStudioSetup();
  const updated=result && (result.lesson_revision??-1)!==(profile(style).revision||0);
  $("requestListening").hidden=sample||!connectedStudio()||(!!result&&!updated)||!selected||takes.find(t=>t.id===selected)?.duration<2;
  $("requestListening").disabled=!!reviewing || listeningQueue.some(j=>j.key===key);
  text("requestListening",message?"Retry AI review":updated?"Review with current lesson":"Review this take with AI");
  const origin=sample?"Prepared example":"AI review";
  text("listeningStatus",message || (result?.model?origin+" · "+result.model:connectedStudio()?"":"AI feedback needs a connected studio."));
  const details=$("listeningDetails");details.replaceChildren();
  function row(label,value,spot){
   const block=element("div","");block.append(element("dt",label),element("dd",value));
   if(spot){
    const replay=element("button","▷  Replay at "+spot.time.toFixed(1)+" s");replay.className="secondary";
    replay.onclick=()=>{if(!mode&&!pending){stopReference();native()?.play(selected,Math.max(0,spot.time-.6),speed);}};block.append(replay);
    if(spot.expected){
     const target=element("button","Hear "+spot.expected);target.className="text-button";target.onclick=()=>hearTarget(spot.expected);block.append(target);
    }
   }
   details.append(block);
  }
  displayPlan(result,sample);
  if(!result)return;
  if(result.status==="insufficient"){
   row("Recording",result.message);if(result.exercise)row("Try this",result.exercise);return;
  }
  for(const spot of result.spots||[]){
   const label=spot.measure?`Measure ${spot.measure}, beat ${spot.beat}`:"Melody";
   const change=midiNumber(spot.expected)-midiNumber(spot.detected);
   const targetName=result.shift_semitones?"In your key the melody lands on":"The score calls for";
   const distance=Math.abs(change)===1?`, one fret ${change<0?"lower":"higher"}`:"";
   const target=`${targetName} ${spot.expected}${distance}.`;
   row(label,`I hear ${spot.detected}. ${target}`,spot);
  }
  if(!result.spots?.length && result.reference==="romance")row("Melody",result.note_check);
  row("Tone",result.tone,result.tone_marker);
  if(result.focus==="count_space" && result.spacing){
   row("Rhythm","There’s a longer space here. Count through it and listen to where the next note lands.",result.spacing);
  }
  row("Try this",result.exercise);
 }
 function nextListening(){
  if(reviewing || !listeningQueue.length)return;
  const job=listeningQueue.shift();reviewing=job.id;
  const pref=profile(job.style), brief=lessonBrief(job.style);
  activeLesson={id:job.id,request:job.request,revision:pref.revision||0};
  const encoded=btoa(String.fromCharCode(...new TextEncoder().encode(JSON.stringify(brief))));
  listeningMessages.set(job.key,"Your teacher is listening…");renderReview();
  if(native().analyzeLesson)native().analyzeLesson(job.id,job.request,encoded);else native().analyze(job.id,job.request);
 }
 function queueListening(id,manual=false){
  const take=takes.find(t=>t.id===id);
  if(!connectedStudio() || !take || take.duration<2)return;
  const request=listeningMode(), key=listeningKey(id,request);
  const cached=cachedListening(key);
  if((cached && (!manual || cached.lesson_revision===(profile(style).revision||0)))||listeningQueue.some(job=>job.key===key)||listeningMessages.get(key)==="Your teacher is listening…")return;
  listeningQueue.push({id,request,key,style});listeningMessages.set(key,"Waiting for AI review…");nextListening();
 }
 $("romanceScore").onchange=()=>{save("fretroom.matchRomance",$("romanceScore").checked?"yes":"no");renderReview();};
 $("connectStudio").onclick=()=>{native()?.enableWifiStudio?.();renderReview();};
 $("requestListening").onclick=()=>queueListening(selected,true);
 function renderReview(){
  const m=measured.get(selected), current=takes.find(t=>t.id===selected), tooShort=current?.duration<2;
  const error=errors.get(selected);
  displayListening();
  $("feedback").hidden=!selected;$("localDetails").hidden=!m;$("analyze").hidden=!error;
  text("reviewHeading",teacher().name+"’s feedback");
  text("analysisStatus",!selected?"":tooShort?"Record at least 2 seconds for feedback.":error || "");
  if(!m)return;
  const reference=style==="metal"?null:selected==="romance-example"?window.RomanceExample.facts:savedReference(selected);
  const result=GuitarStudio.review(style,m,lessonNotes(style),reference);
  text("reviewHeading",teacher().name+"’s feedback");text("finding",result.title);text("sharedObservation",result.observation);
  $("replayMoment").hidden=!result.marker;
  if(result.marker){text("replayMoment","▷  Replay at "+result.marker.time.toFixed(1)+" s");$("replayMoment").onclick=()=>native()?.play(selected,Math.max(0,result.marker.time-.45),speed);}
  $("categories").replaceChildren(...result.rows.map(([name,value])=>{const row=document.createElement("div");row.append(element("dt",name),element("dd",value));return row;}));
  $("exercisePlan").replaceChildren(...result.plan.map(([name,value])=>{const li=document.createElement("li");li.append(element("strong",name),element("p",value));return li;}));
  $("openDrill").hidden=result.title==="Too quiet to review";
  text("openDrill",style==="metal"?"Open picking drill":"Open right-hand drill");
  $("openDrill").onclick=()=>{
   pattern=style==="metal"?"alternate":/tremolo/i.test(lessonNotes(style))?"tremolo":"pima";
   const tempo=lessonNotes(style).match(/\b(\d{2,3})\s*bpm\b/i);
   if(tempo && Number(tempo[1])>=30 && Number(tempo[1])<=120)bpm=Number(tempo[1]);
   selectTab("practice");renderLesson();
  };
  $("appliedCue").hidden=!result.cue;text("appliedCue",result.cue?"From your lesson notes · "+result.cue:"");
 }
 function measureSelected(){
  const current=takes.find(t=>t.id===selected);
  if(!current||current.duration<2||measured.has(selected)||waiting.has(selected)||errors.has(selected))return;
  waiting.add(selected);native()?.measureTake(selected);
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
  if(e.type==="takes"){takes=e.takes;if(e.selected){recordSaving=false;revealAfter=e.selected;text("recordStatus","Recording saved");}renderTakes(e.selected);if(e.selected){reveal("takeCard");queueListening(e.selected);}return;}
  if(e.type==="playback"){if(e.id===selected){playing=e.playing;text("play",playing?"Ⅱ":"▷");$("play").setAttribute("aria-label",playing?"Pause recording":"Play recording");if(Number.isFinite(e.position)&&!seeking){position=e.position;$("seek").value=position;text("playTime",time(position));}}return;}
  if(e.type==="studioMeasurement"||e.type==="measureError"){
   waiting.delete(e.id);
   if(e.take){measured.set(e.id,GuitarStudio.timing(e.take));errors.delete(e.id);}else errors.set(e.id,e.message||"Could not read this recording.");
   if(e.id===selected){renderReview();if(e.take && e.id===revealAfter){revealAfter="";reveal("feedback");}}return;
  }
  if(e.type==="notesImported"){if(e.style===style){$("lessonNotes").value=e.notes;previewGoal();text("notesStatus","File opened. Save notes to apply them.");}return;}
  if(e.type==="notesError"){if(e.style===style)text("notesStatus",e.message);return;}
  if(e.type==="analysisStarted"){reviewing=e.id;renderReview();return;}
  if(e.type==="analysis"||e.type==="analysisError"){
   reviewing=null;
   if(e.request?.startsWith("listen-")){
    const key=listeningKey(e.id,e.request);
    listeningMessages.delete(key);
    if(e.result){
     if(activeLesson?.id===e.id && activeLesson.request===e.request)e.result.lesson_revision=activeLesson.revision;
     listeningResults.set(key,e.result);save(key,JSON.stringify(e.result));
    }
    else listeningMessages.set(key,e.message||"The listening review is unavailable. Try again.");
    activeLesson=null;renderReview();nextListening();return;
   }
   if(e.result){
    const facts={melody:e.result.melody,timing:e.result.timing,moments:e.result.moments};
    references.set(e.id,facts);
    if(facts.melody?.status==="recognized")save("fretroom.reference."+e.id,JSON.stringify(facts));
   }
   renderReview();nextListening();return;
  }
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
  const sampleStyle=id==="metal-example"?"metal":isExample(id)?"classical":null;
  if(sampleStyle && style!==sampleStyle){
   drafts.set(style,$("lessonNotes").value);style=sampleStyle;native()?.preferStyle?.(style);save("fretroom.studio.style",style);displayTeacher();
   if(drafts.has(style)){$("lessonNotes").value=drafts.get(style);previewGoal();}
  }
  renderTakes(id);
 }
 $("takes").onchange = () => chooseTake($("takes").value);
 $("tryExample").onclick = () => {
  chooseTake(style==="classical"?"note-example":teacher().sample);
  reveal("takeCard");
 };
 $("play").onclick=()=>native()?.play(selected,playing?-1:position,speed);
 $("seek").oninput=()=>{position=Number($("seek").value);text("playTime",time(position));};$("seek").onchange=()=>{seeking=false;native()?.seek(position);};$("seek").onpointerdown=()=>{seeking=true;};$("seek").onpointercancel=()=>{seeking=false;};
 $("speed").onclick=()=>{speed=speed===1?.75:1;text("speed",speed===1?"1×":"¾×");if(playing)native()?.play(selected,position,speed);};
 $("save").onclick=()=>native()?.save(selected);$("share").onclick=()=>native()?.shareTake(selected);
 $("analyze").onclick=()=>{errors.delete(selected);renderReview();measureSelected();};
 for(const b of document.querySelectorAll("[data-style]"))b.onclick=()=>{
  if(b.dataset.style===style)return;
  drafts.set(style,$("lessonNotes").value);style=b.dataset.style;native()?.preferStyle?.(style);save("fretroom.studio.style",style);displayTeacher();
  if(drafts.has(style)){$("lessonNotes").value=drafts.get(style);previewGoal();}
  if(isExample(selected))chooseTake(teacher().sample);else renderReview();
 };
 const drafts=new Map();
 $("saveNotes").onclick=()=>setNotes($("lessonNotes").value.trim());
 $("clearNotes").onclick=()=>{$("lessonGoal").value="";$("shareCue").checked=false;setNotes("");};
 $("importNotes").onclick=()=>native()?.pickNotes ? native().pickNotes(style) : $("notesFile").click();
 $("notesFile").onchange=async()=>{
  const file=$("notesFile").files[0],originalStyle=style;$("notesFile").value="";if(!file)return;
  try{
   if(!/\.(txt|md)$/i.test(file.name)||file.size>65536)throw Error("Choose a .txt or .md file up to 64 KB.");
   const value=new TextDecoder("utf-8",{fatal:true}).decode(await file.arrayBuffer());
   if(value.includes("\0")||value.length>16000)throw Error("Use plain text up to 16,000 characters.");
   if(originalStyle!==style){drafts.set(originalStyle,value);return;}
   $("lessonNotes").value=value;previewGoal();text("notesStatus","File opened. Save notes to apply them.");
  }catch(e){if(originalStyle===style)text("notesStatus",e instanceof TypeError?"Choose a UTF-8 text file.":e.message);}
 };
 displayTeacher();renderLesson();renderStrings();selectTab("record");renderReview();controls();
})();
