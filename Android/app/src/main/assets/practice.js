"use strict";
(()=>{
 const $=id=>document.getElementById(id),native=()=>window.FretroomNative;
 const text=(id,value)=>{$(id).textContent=value;};
 const time=value=>`${Math.floor(Math.max(0,value)/60)}:${Math.floor(Math.max(0,value)%60).toString().padStart(2,"0")}`;
 const get=(key,fallback)=>{try{return localStorage.getItem(key)||fallback;}catch{return fallback;}};
 const save=(key,value)=>{try{localStorage.setItem(key,value);}catch{}};
 const lessons={
  pima:{fingers:["P","I","M","A"],strings:[6,3,2,1],sub:4},
  pami:{fingers:["P","A","M","I"],strings:[6,1,2,3],sub:4},
  pimami:{fingers:["P","I","M","A","M","I"],strings:[6,3,2,1,2,3],sub:3},
  tremolo:{fingers:["P","A","M","I"],strings:[6,1,1,1],sub:4}
 };
 const style="classical";
 const library=window.TeacherExercises;
 for(const [id,drill] of Object.entries(library)){
  if(!drill.steps)continue;
  lessons[id]={steps:drill.steps,sub:1};
  $("pattern").add(new Option(drill.title,id));
 }
 let assignedCue="", assignedSteps=null;
 let matchedSteps=0, pitchWindow=0, lastMidi=-1, stablePitch=0;
 function pitchSteps(){return pattern!=="pulse" && (assignedSteps||lessons[pattern].steps)?.every(s=>s.note);}
 function checkStepPitch(e){
  const age=performance.now()-pitchWindow;
  if(!pitchWindow||age<65||age>500||e.clarity<.85||!e.hz)return;
  const midi=Math.round(69+12*Math.log2(e.hz/440));
  stablePitch=midi===lastMidi?stablePitch+1:1;lastMidi=midi;
  if(stablePitch<2)return;
  const steps=assignedSteps||lessons[pattern].steps, expected=steps[matchedSteps%steps.length].note;
  const heard=["C","C♯","D","D♯","E","F","F♯","G","G♯","A","A♯","B"][midi%12]+(Math.floor(midi/12)-1);
  pitchWindow=0;
  if(midi===midiNumber(expected)){matchedSteps++;guideProgress(matchedSteps);text("pitchCheck","Matched "+expected);}
  else text("pitchCheck","Heard "+heard+" · try "+expected+" again");
 }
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
 let pitchContext, referenceGeneration=0;
 const referenceTones=new Set();
 function stopReference(){
  referenceGeneration++;
  for(const tone of referenceTones){try{tone.stop();}catch{}}
  referenceTones.clear();
 }
 function midiNumber(name){
  const pitch=/^([A-G])([♯#♭b]?)([0-8])$/.exec(name);
  if(!pitch)return NaN;
  const diatonic={C:0,D:2,E:4,F:5,G:7,A:9,B:11};
  const accidental={"♯":1,"#":1,"♭":-1,"b":-1};
  return (Number(pitch[3])+1)*12+diatonic[pitch[1]]+(accidental[pitch[2]]||0);
 }
 function hearTarget(name){return hearNotes([name]);}
 async function hearNotes(names){
  const pitches=names.map(midiNumber);
  if(!pitches.length||!pitches.every(Number.isFinite)||mode||pending||recordSaving)return;
  try{
   native()?.stopTakePlayback();stopReference();
   const generation=referenceGeneration;
   pitchContext ??= new (window.AudioContext||window.webkitAudioContext)();
   await pitchContext.resume();if(generation!==referenceGeneration||mode||pending||recordSaving)return;
   const now=pitchContext.currentTime,step=(pattern==="sustain"?2:1)*60/bpm;
   pitches.forEach((midi,i)=>{
    const tone=pitchContext.createOscillator(),gain=pitchContext.createGain(),when=now+i*step;
    const length=names.length===1 ? .70 : Math.min(.85,.85*step);
    tone.type="triangle";tone.frequency.value=440*2**((midi-69)/12);
    gain.gain.setValueAtTime(.0001,when);gain.gain.exponentialRampToValueAtTime(.16,when+.015);gain.gain.exponentialRampToValueAtTime(.0001,when+length);
    tone.connect(gain);gain.connect(pitchContext.destination);referenceTones.add(tone);
    tone.onended=()=>{referenceTones.delete(tone);tone.disconnect();gain.disconnect();};
    tone.start(when);tone.stop(when+length+.015);
   });
  }catch{notify("Couldn’t play the example.");}
 }
 function controls(){
  const busy=!!mode||pending;
  for(const id of ["pattern","tempo","slower","faster","hear","start","metronome","slowGuide"])$(id).disabled=busy;
  $("exampleStatus").hidden=mode!=="example";
  $("stop").hidden=mode!=="practice";$("stop").disabled=pending;
  $("record").disabled=recordSaving||pending||(busy&&mode!=="record");$("record").classList.toggle("recording",mode==="record");
  $("record").innerHTML=mode==="record"?'<span class="record-dot"></span>Stop & save':'<span class="record-dot"></span>Record';
  $("tune").disabled=pending||(busy&&mode!=="tuner");text("tune",mode==="tuner"?"Stop tuner":"Start tuner");
  for(const id of ["takes","play","save","share","seek","speed"])$(id).disabled=busy||recordSaving||!selected;
  $("tryExample").disabled = busy || recordSaving;$("importTake").disabled=busy||recordSaving;
  $("exports").hidden=isExample(selected);
 }
 $("importTake").onclick=()=>$("importFile").click();
 $("importFile").onchange=async()=>{
  const picker=$("importFile"),file=picker.files[0];picker.value="";
  if(!file||!native()?.beginImport)return;
  recordSaving=true;controls();text("recordStatus","Importing audio…");
  let context;
  try{
   context=new (window.AudioContext||window.webkitAudioContext)({sampleRate:24000});
   const {pcm,rate}=await decodeGuitarFile(file,context);
   if(!native().beginImport(rate,pcm.length))throw Error("Could not start the import.");
   const block=8192;
   for(let i=0;i<pcm.length;i+=block){
    const bytes=new Uint8Array(Math.min(block,pcm.length-i)*2);
    const out=new DataView(bytes.buffer);
    for(let j=0;j<bytes.length/2;j++)out.setInt16(j*2,Math.round(32767*Math.max(-1,Math.min(1,pcm[i+j]))),true);
    if(!native().importChunk(btoa(String.fromCharCode(...bytes))))throw Error("Could not save the imported audio.");
   }
   if(!native().finishImport())throw Error("Could not finish the import.");
  }catch(e){native()?.cancelImport?.();notify(e.message||"Could not read that audio file.");text("recordStatus","Import failed");}
  finally{if(context)await context.close().catch(()=>{});recordSaving=false;controls();}
 };
 const fingerNames={P:"Thumb",I:"Index",M:"Middle",A:"Ring"};
 function positionFor(step){
  if(!step.note)return "";
  const specific=/String (\d) · fret (\d+)/i.exec(step.label);
  if(specific)return "String "+specific[1]+" · fret "+specific[2];
  const tuning=[64,59,55,50,45,40],midi=midiNumber(step.note);
  const idx=tuning.findIndex(n=>midi>=n && midi-n<=19);
  if(idx<0)return "";
  const fret=midi-tuning[idx];
  return "String "+(idx+1)+(fret?" · fret "+fret:" · open");
 }
 function playPair(steps){
  const locations=steps.map(s=>positionFor(s));
  const same=locations.map(s=>/^String (\d) · fret (\d+)$/.exec(s));
  if(same.every(Boolean) && same[0][1]===same[1][1]){
   const frets=same.map(m=>Number(m[2])),distance=Math.abs(frets[0]-frets[1]);
   const label=i=>distance>0 && distance<=3?" with your "+(frets[i]===Math.min(...frets)?"index":["","middle","ring","little"][distance])+" finger":"";
   return `On string ${same[0][1]}, press fret ${frets[0]}${label(0)} and pluck once (${steps[0].note}). Then play fret ${frets[1]}${label(1)} (${steps[1].note}).`;
  }
  return "Play "+steps.map((s,i)=>s.note+" on "+locations[i].toLowerCase().replace(" · ",", ")).join(", then ")+". Pluck each once.";
 }
 function subdivision(){return !lessons[pattern].steps && $("slowGuide").checked?1:lessons[pattern].sub;}
 function nativePattern(){return lessons[pattern].steps?"guided":pattern+($("slowGuide").checked?"-slow":"");}
 function guideFor(steps){
  const guide=library[pattern]?.guide?.slice() || [];
  if(!guide.length){
   const lesson=lessons[pattern];
   const order=lesson.fingers.map((f,i)=>fingerNames[f].toLowerCase()+" on "+lesson.strings[i]).join(", ");
   guide.push("Leave all strings open. String 1 is the thinnest and string 6 is the thickest.",
    "Using your picking hand, pluck "+order+".","Repeat four rounds. Give each pluck the same amount of time.");
  }
  if(pattern==="transition" && steps?.every(s=>s.note)){
   guide[0]="String 1 is the thinnest. Tap each tile to hear the note before you play it.";
   guide[1]=playPair(steps);
  }
  if(pattern==="sustain" && steps?.[0]?.note){
   const pos=positionFor(steps[0]);
   guide[0]=pos.endsWith("open")?"Use "+pos.split(" · ")[0].toLowerCase()+" and leave it open. Skip the fretting-hand reset.":"Find "+pos.toLowerCase().replace(" · ",", ")+". Press just behind the metal wire. String 1 is the thinnest.";
   if(pos.endsWith("open"))guide[2]="Repeat three times. Listen for a rattle while the string rings.";
  }
  return guide;
 }
 function renderLesson(){
  const l=lessons[pattern];$("pattern").value=pattern;$("tempo").value=bpm;text("targetBpm",bpm);
  const steps=assignedSteps||l.steps;
  $("practiceSteps").replaceChildren(...guideFor(steps).map(s=>element("li",s)));
  $("slowGuideRow").hidden=!!l.steps;
  text("assignmentCue",assignedCue);$("assignmentCue").hidden=!assignedCue;
  if(steps){
   $("fingers").replaceChildren(...steps.map((step,i)=>{
    const tile=element("button","");tile.className="finger";tile.dataset.guide="";
    tile.append(element("strong",step.note||String(i+1)),element("span",positionFor(step)||step.label));
    tile.disabled=!step.note;tile.setAttribute("aria-label",step.label+(step.note?" · "+positionFor(step)+" · Hear "+step.note:""));
    tile.onclick=()=>hearTarget(step.note);return tile;
   }));
  }else{
   $("fingers").replaceChildren(...l.fingers.map((finger,i)=>{const tile=element("div","");tile.className="finger";tile.append(element("strong",fingerNames[finger]),element("span","String "+l.strings[i]));return tile;}));
  }
  $("live").hidden=true;$("liveStep").hidden=true;
  text("subdivision",subdivision()===1?"One pluck per beat":subdivision()+" plucks per beat"+(pattern==="pimami"?" · 2 beats per pattern":""));
  text("fingerLegend",pitchSteps()?"Tap a note to hear it. Play one note at a time to advance.":steps?"Each detected pluck advances the guide.":"P = thumb · I = index · M = middle · A = ring.");
  $("hear").hidden=!!steps && !steps.every(s=>s.note);
  text("hear",steps?"▷ Hear the steps":"▷ Hear pattern");
  $("metronomeRow").hidden=false;
  $("metronome").checked = get("fretroom.click."+pattern,pattern==="pulse"?"on":pattern==="tremolo"?get("fretroom.tremolo.click","off"):"off") === "on";
  save("fretroom.live.pattern",pattern);save("fretroom.live.bpm",String(bpm));controls();
 }
 function guideProgress(count){
  const l=lessons[pattern],steps=assignedSteps||l.steps;
  const labels=steps?steps.map(s=>positionFor(s)||s.label):l.fingers.map((f,i)=>fingerNames[f]+" · string "+l.strings[i]);
  const index=count%labels.length;
  for(const [i,tile] of [...$("fingers").children].entries()){
   if(i===index)tile.setAttribute("aria-current","step");else tile.removeAttribute("aria-current");
  }
  text("liveStep",labels[index]+(steps?.[index].note?" · "+steps[index].note:"")+" · Round "+(1+Math.floor(count/labels.length)));
  $("liveStep").hidden=false;
 }
 function openAssignment(id,plan={},spot){
  if(!library[id]||mode||pending||recordSaving)return;
  const drill=library[id];pattern=drill.pattern||id;
  assignedCue=plan.stage==="apply"?"Next, try it in the piece. "+(plan.play||drill.apply):"";
  assignedSteps=null;
  if(id==="transition" && spot?.previous && spot.expected){
   assignedSteps=[{label:"Previous note",note:spot.previous},{label:"Landing note",note:spot.expected}];
  }else if(id==="sustain" && spot?.melody_note && plan.stage!=="apply"){
   assignedSteps=drill.steps.map(step=>({...step,note:spot.melody_note}));
   assignedCue="Play the melody note at the marker twice. Let it ring after each pluck.";
  }
  if(plan.bpm)bpm=Math.max(30,Math.min(120,plan.bpm));
  selectTab("practice");renderLesson();
 }
 function notify(message){text("notice",message);$("notice").hidden=false;clearTimeout(noticeTimer);noticeTimer=setTimeout(()=>$("notice").hidden=true,7000);}
 function level(id,rms){$(id).style.width=Math.min(100,Math.max(0,(20*Math.log10(Math.max(.00001,rms))+65)/55*100))+"%";}
 function start(next){
  stopReference();
  if(mode||pending||recordSaving)return;if(!native()){notify("Open the Android app to use the microphone.");return;}
  mode=next;pending=true;$("notice").hidden=true;playing=false;
  if(next==="practice"){
   last=null;$("live").hidden=false;text("mode","Microphone");text("guidance","Stay quiet for 2 seconds");text("liveNumber","—");text("spread","—");text("plucks","0");text("remaining","0:30");$("pluckLight").classList.remove("hit");
   matchedSteps=0;pitchWindow=0;text("pitchCheck","");guideProgress(0);native().start(nativePattern(),bpm,false,$("metronome").checked);setTimeout(()=>$("live").scrollIntoView({block:"nearest",behavior:"smooth"}),80);
  }else if(next==="example"){$("live").hidden=true;native().start(nativePattern(),bpm,true,false);}
  else if(next==="record"){text("recordTime","0:00");text("recordStatus","Opening microphone…");native().record();}
  else{resetTuner();text("tunerStatus","Listening…");native().tune();}
  controls();
 }
 function stop(){if(mode==="record"){recordSaving=true;text("recordStatus","Saving…");}native()?.stop();controls();}
 function finish(){
  if(mode==="practice"){
   const length=lessons[pattern].fingers?.length||(assignedSteps||lessons[pattern].steps).length;
   const rounds=Math.floor((pitchSteps()?matchedSteps:(last?.count||0))/length);
   text("liveStep",rounds+" complete "+(rounds===1?"round":"rounds")+" · "+(last?.count||0)+" plucks");
   text("mode","Practice finished");text("guidance",last&&last.count>=8?"Timing estimate":"Not enough clear plucks. Try closer to the guitar.");
   if(last&&last.count>=8){text("liveNumber",Math.round(last.overallTempo));text("spread",Math.round(last.overallSpread)+" ms");}
   $("levelFill").style.width="0%";$("pluckLight").classList.remove("hit");
  }
  if(mode==="tuner"){resetTuner();text("tunerStatus","Ready");}
  if(mode==="record"){$("recordLevel").style.width="0%";}
  mode="";pending=false;controls();
 }
 function selectTab(next){
  if(next===tab)return;stopReference();if(mode||pending)stop();else native()?.stopTakePlayback();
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
  text("tryExample","Hear a note correction");text("noteLabel","Lesson notes for "+t.name);
  $("lessonNotes").value=lessonNotes(style);$("lessonNotes").placeholder="e.g. Bring out the melody in bars 5–8 at 72 BPM.";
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
 function listeningMode(){return $("romanceScore").checked?"listen-classical-romance":"listen-classical";}
 function listeningKey(id,request){return "fretroom.listening.v2."+id+"."+request;}
 function connectedStudio(){return !window.FretroomOnDeviceReviews || !!window.studioConnected?.() || !!native()?.wifiStudioEnabled?.();}
 function cachedListening(key){
  if(listeningResults.has(key))return listeningResults.get(key);
  try{return JSON.parse(get(key,"null"));}catch{return null;}
 }
 function showStudioSetup(){
  const connected=connectedStudio();
  $("scoreOption").hidden=false;
  $("connectStudio").hidden=connected || !native()?.enableWifiStudio;
  text("autoNotice",connected?"AI automatically reviews the first 30 seconds of new recordings and imports. Your studio can send that audio to OpenAI.":"Connect a studio for automatic AI feedback. Recordings stay here until you connect and request a review.");
 }
 function displayPlan(result,sample){
  const brief=lessonBrief(style);
  let plan=result?.practice_plan;
  if(!plan && result?.status==="reviewed"){
   const id=brief.goal || (result.spots?.length?"transition":result.scratch?"attack":brief.last || "voicing");
   const drill=library[id];
   if(drill)plan={id,title:drill.title,play:drill.isolate,check:drill.check,bpm:brief.bpm,reason:brief.goal?"Lesson focus":sample?"Example exercise":"Practice suggestion"};
  }
  $("twinPlan").hidden=!plan;
  if(!plan)return;
  const stage=plan.stage==="apply"?"In the piece":"In isolation";
  const earlier=!sample && result.lesson_revision!==(profile(style).revision||0);
  text("planSource",(earlier?"Earlier lesson":plan.reason)+" · "+stage);
  text("planTitle",plan.title);
  const target=plan.id==="transition" && result.spots?.[0];
  const instructions=target && plan.stage!=="apply"?playPair([{note:target.previous},{note:target.expected}]):plan.play;
  text("planPlay",instructions+(plan.bpm?(plan.tempo_source==="opening"?" Opening tempo: ":" Lesson tempo: ")+plan.bpm+" BPM.":""));text("planCheck",plan.check);
  const practiced=lastPractice(style)===plan.id;
  text("markPlan",practiced?"Practiced ✓":"Mark practiced");$("markPlan").setAttribute("aria-pressed",String(practiced));
  $("markPlan").onclick=()=>{save("fretroom.teacher.last."+style,practiced?"":plan.id);showLastPractice();displayPlan(result,sample);};
  $("launchPlan").hidden=false;
  $("launchPlan").onclick=()=>openAssignment(plan.id,plan,plan.id==="sustain"?result.buzz:result.spots?.[0]);

 }
 function replayExamples(result,moments,add){
  const candidates=result.matched_bars?.length?result.matched_bars:result.pluck_groups||[];
  if(!candidates.length)return;
  const start=candidates[0].time,end=candidates[candidates.length-1].time;
  const occupied=moments.map(m=>m[2].time);
  const separation=Math.max(1.35,Math.min(4,(end-start)/5));
  for(const target of [start,end,(start+end)/2]){
   const candidate=candidates.filter(c=>occupied.every(t=>Math.abs(c.time-t)>=separation)).sort((a,b)=>Math.abs(a.time-target)-Math.abs(b.time-target))[0];
   if(!candidate)continue;
   occupied.push(candidate.time);
   if(candidate.kind==="matched_bar"){
    add([`Measure ${candidate.measure} · Melody matched`,`The three melody notes ${candidate.notes.join(" → ")} follow the score. Listen for this line above the bass.`,candidate]);
   }else{
    add(["Four plucks to compare",`In this group of four, the typical gap was ${(candidate.typical_ms/1000).toFixed(2)} s. Tap replay and count along.`,candidate]);
   }
  }
 }
 function showOverview(result,measurement){
  const score=result?.playing_score, overview=result?.overview;
  const previousMatch=!score && result?.review_version<5 && result.score_match?.matched_notes;
  $("playingScore").hidden=!score && !previousMatch;$("scoreDetails").hidden=!score;
  text("scoreHeading",score?"Playing score":"Melody match");
  if(previousMatch){
   const identified=previousMatch+(result.spots?.length||0);
   text("scoreValue",previousMatch+"/"+identified);
   text("scoreBasis","Pitches matched in this saved review. Update the review for a playing score.");
  }
  if(score){
   text("scoreValue",score.value+"/100");
   text("scoreBasis",`${score.matched}/${score.pitches} pitches matched · ${score.steady}/${score.beats} beats near the opening pace`);
   text("scoreRule",`On the passages Jun could place, melody and pulse each count for half. For pulse, a beat counts if its length is within 20% of your starting pace (about ${score.opening_bpm} BPM). Intentional pauses can lower this practice score. Tone is discussed separately.`+(score.unclear?` ${score.unclear} unclear melody ${score.unclear===1?"note was":"notes were"} left out of the pitch score.`:""));
  }
  const local=!result && measurement;
  $("takeOverview").hidden=!overview && !local && !score && result?.status!=="reviewed";
  text("overallHeading",local?"On-device overview":"Overall feedback");
  let assessment=overview?.assessment, priority=overview?.priority;
  if(!assessment && result?.status==="reviewed"){
   assessment=[result.reference==="romance"?result.note_check:"",result.tone].filter(Boolean).join(" ");
  }else if(local){
   assessment=local.quiet?"The recording is too quiet to follow the guitar.":local.clipped?"The loudest plucks overloaded the microphone.":local.mid?`I picked up ${local.hits} attacks in the first ${time(local.duration)}. The typical gap between them was ${(local.mid/1000).toFixed(2)} s.`:"There were too few distinct plucks to follow a phrase.";
   priority=local.quiet?"Bring the phone closer and record a short phrase.":local.clipped?"Move the phone a little farther away and try the phrase again.":"";
  }
  text("overallAssessment",assessment||"");text("overallPriority",priority||"");
 }
 function displayListening(){
  const sample=isExample(selected), base=listeningMode(), take=takes.find(t=>t.id===selected);
  const key=listeningKey(selected,base), fullKey=listeningKey(selected,base+"-full");
  const opening=cachedListening(key), full=cachedListening(fullKey);
  const revision=profile(style).revision||0;
  const current=r=>r?.review_version===5 && r.lesson_revision===revision;
  const result=sample?window.ListeningExamples?.[selected]:(current(full)?full:current(opening)?opening:full||opening);
  const message=listeningMessages.get(fullKey)||listeningMessages.get(key);
  showStudioSetup();
  const ready=!sample && connectedStudio() && take?.duration>=2;
  $("requestListening").hidden=!ready || current(opening) || current(full);
  $("requestFullListening").hidden=!ready || take.duration<=30 || current(full);
  for(const [button,k] of [["requestListening",key],["requestFullListening",fullKey]]){
   $(button).disabled=!!reviewing || listeningQueue.some(j=>j.key===k);
  }
  text("requestListening",listeningMessages.has(key)?"Retry AI review":opening && opening.review_version<5?"Update feedback & score":opening?"Review with current lesson":"Review this take with AI");
  text("requestFullListening",full && full.review_version<5?"Update full-take feedback & score":"Review full take · local AI");
  const origin=sample?"Prepared example":"AI review";
  text("listeningStatus",message || (result?.model?origin+" · "+result.model:connectedStudio()?"":"AI feedback needs a connected studio."));
  $("reviewScope").hidden=!result;
  if(result)text("reviewScope",result.scope==="full"?"Full take · "+time(result.duration):take?.duration>30?"First 30 seconds of "+time(take.duration):"Recording · "+time(result.duration||take?.duration||0));
  const measurement=measured.get(selected);
  showOverview(result,measurement);
  $("momentHeading").hidden=true;
  $("momentPicker").hidden=true;
  $("feedbackJump").hidden=!result && !measurement;
  text("feedbackJump","See feedback");
  const details=$("listeningDetails");details.replaceChildren();
  function row(label,value,spot,drill){
   const block=element("div","");block.append(element("dt",label),element("dd",value));
   if(spot){
    const replay=element("button","▷  Replay at "+spot.time.toFixed(1)+" s");replay.className="secondary";
    replay.onclick=()=>{if(!mode&&!pending){stopReference();native()?.play(selected,Math.max(0,spot.time-.6),speed);}};block.append(replay);
    if(spot.expected){
     const target=element("button","Hear "+spot.expected);target.className="text-button";target.onclick=()=>hearTarget(spot.expected);block.append(target);
    }
   }
   if(drill){
    const button=element("button","Practice · "+library[drill].title);button.className="text-button";
    button.onclick=()=>openAssignment(drill,{bpm:lessonBrief(style).bpm || (drill==="pulse"?spot?.early_bpm:0)},spot);block.append(button);
   }
   details.append(block);
  }
  function renderMoments(list){
   $("momentHeading").hidden=!list.length;
   if(list.length)text("feedbackJump",`See feedback · ${list.length} ${list.length===1?"moment":"moments"}`);
   text("momentHeading",list.length+(list.length===1?" moment to replay":" moments to replay"));
   const ordered=list.sort((a,b)=>a[2].time-b[2].time);
   const picker=$("momentPicker");
   picker.hidden=ordered.length<2;
   picker.replaceChildren(new Option("Jump to a moment…",""));
   for(const [index,entry] of ordered.entries()){
    row(...entry);
    picker.add(new Option(time(entry[2].time)+" · "+entry[0],String(index)));
   }
   picker.onchange=()=>{
    if(picker.value==="")return;
    const block=details.children[Number(picker.value)];
    block.scrollIntoView({block:"center",behavior:"smooth"});
    block.querySelector("button.secondary")?.click();
   };
  }
  displayPlan(result,sample);
  if(!result){
   if(measurement && !measurement.quiet && !measurement.clipped){
    const local=(measurement.spaces||[]).map(s=>["Longer pluck spacing",`There is a ${(s.gap_ms/1000).toFixed(2)} s gap between these attacks.`,s,"pulse"]);
    replayExamples(measurement,local,entry=>local.push(entry));
    renderMoments(local);
   }
   return;
  }
  if(result.status==="insufficient"){
   row("Recording",result.message);if(result.exercise)row("Try this",result.exercise);return;
  }
  const moments=[];
  for(const spot of result.spots||[]){
   const change=midiNumber(spot.expected)-midiNumber(spot.detected);
   const targetName=result.shift_semitones?"In your key the melody lands on":"The score calls for";
   const distance=Math.abs(change)===1?`, one fret ${change<0?"lower":"higher"}`:"";
   moments.push([`Measure ${spot.measure}, beat ${spot.beat} · Melody`,`I hear ${spot.detected}. ${targetName} ${spot.expected}${distance}.`,spot,"transition"]);
  }
  for(const s of result.unclear_notes||[]){
   moments.push([`Measure ${s.measure}, beat ${s.beat} · Melody unclear`,`I couldn’t pick out the expected ${s.expected} here. Compare the top note with the reference.`,s,"transition"]);
  }
  for(const s of result.timing_spots||[]){
   moments.push([`Measure ${s.measure}, beat ${s.beat} · Longer beat`,`You held this beat for ${(s.gap_ms/1000).toFixed(2)} s. Nearby beats lasted about ${(s.usual_ms/1000).toFixed(2)} s. Listen for whether you want that pause.`,s,"pulse"]);
  }
  for(const s of result.buzz_spots || (result.buzz?[result.buzz]:[])){
   moments.push(["Possible string buzz","There’s a repeated rattling sound while this note rings. Compare it with the next pluck.",s,"sustain"]);
  }
  for(const t of result.tempo_changes || (result.tempo_change?[result.tempo_change]:[])){
   const faster=t.change_percent>0;
   const phrase=t.basis==="score"?`By measure ${t.measure}, beat ${t.beat}, the melody went from about ${t.early_bpm} to ${t.late_bpm} BPM.`:`The space between plucks went from about ${t.early_ms} to ${t.late_ms} ms.`;
   const heading=t.basis==="score"?(faster?"Picking up speed":"Slowing down"):(faster?"Closer plucks":"Wider pluck spacing");
   moments.push([heading,phrase+" Listen here and decide if the change fits the phrase.",t,"pulse"]);
  }
  for(const s of result.scratches || (result.scratch?[result.scratch]:[])){
   moments.push(["Tone · attack","This pluck has a noisier start than the ones around it.",s,"attack"]);
  }
  if(result.tone_marker && !moments.some(m=>Math.abs(m[2].time-result.tone_marker.time)<.09)){
   moments.push(["Tone",result.tone,result.tone_marker,"attack"]);
  }
  for(const s of result.spaces || (result.spacing?[result.spacing]:[])){
   if(moments.some(m=>Math.abs(m[2].time-s.time)<.25))continue;
   moments.push(["Longer pluck spacing",`There was ${(s.gap_ms/1000).toFixed(2)} s between these plucks, compared with a usual ${(s.typical_ms/1000).toFixed(2)} s. Count through the gap on replay.`,s,"pulse"]);
  }
  const examples=(result.matched_bars || result.pluck_groups || !measurement)?result:measurement;
  replayExamples(examples,moments,entry=>moments.push(entry));
  renderMoments(moments);
  if(!result.overview && !result.spots?.length && result.reference==="romance")row("Melody",result.note_check);
  if(!result.tone_marker && !result.scratch && result.tone)row("Tone",result.tone);
  const focusDrills={pitch_transition:"transition",even_edge:"attack",steady_pulse:"pulse",clear_sustain:"sustain",change_key:"transition",join_notes:"transition",match_colour:"attack",contrast_colour:"attack",repeat_control:"voicing",voice_melody:"voicing"};
  const target=result.focus==="pitch_transition" && result.spots?.[0];
  const tip=target?playPair([{note:target.previous},{note:target.expected}]):result.exercise;
  row("Try this",tip);
  const focus=focusDrills[result.focus];
  if(focus && focus!==result.practice_plan?.id && !["pitch_transition","steady_pulse","clear_sustain"].includes(result.focus)){
   const button=element("button","Open exercise");button.className="text-button";button.onclick=()=>openAssignment(focus,{bpm:lessonBrief(style).bpm},result.spots?.[0]);details.lastChild.append(button);
  }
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
 function queueListening(id,manual=false,whole=false){
  const take=takes.find(t=>t.id===id);
  if(!connectedStudio() || !take || take.duration<2)return;
  const request=listeningMode()+(whole?"-full":""), key=listeningKey(id,request);
  const cached=cachedListening(key);
  if((cached && (!manual || (cached.review_version===5 && cached.lesson_revision===(profile(style).revision||0))))||listeningQueue.some(job=>job.key===key)||listeningMessages.get(key)==="Your teacher is listening…")return;
  listeningQueue.push({id,request,key,style});listeningMessages.set(key,"Waiting for AI review…");nextListening();
 }
 $("romanceScore").onchange=()=>{save("fretroom.matchRomance",$("romanceScore").checked?"yes":"no");renderReview();};
 $("connectStudio").onclick=()=>{native()?.enableWifiStudio?.();renderReview();};
 $("feedbackJump").onclick=()=>$("feedback").scrollIntoView({block:"start",behavior:"smooth"});
 $("requestListening").onclick=()=>queueListening(selected,true);
 $("requestFullListening").onclick=()=>queueListening(selected,true,true);
 function renderReview(){
  const m=measured.get(selected), current=takes.find(t=>t.id===selected), tooShort=current?.duration<2;
  const error=errors.get(selected);
  displayListening();
  $("feedback").hidden=!selected;$("localDetails").hidden=!m;$("analyze").hidden=!error;
  text("reviewHeading",teacher().name+"’s feedback");
  text("analysisStatus",!selected?"":tooShort?"Record at least 2 seconds for feedback.":error || "");
  if(!m)return;
  const reference=selected==="romance-example"?window.RomanceExample.facts:savedReference(selected);
  const result=GuitarStudio.review(style,m,lessonNotes(style),reference);
  text("reviewHeading",teacher().name+"’s feedback");text("finding",result.title);text("sharedObservation",result.observation);
  $("replayMoment").hidden=!result.marker;
  if(result.marker){text("replayMoment","▷  Replay at "+result.marker.time.toFixed(1)+" s");$("replayMoment").onclick=()=>native()?.play(selected,Math.max(0,result.marker.time-.45),speed);}
  $("categories").replaceChildren(...result.rows.map(([name,value])=>{const row=document.createElement("div");row.append(element("dt",name),element("dd",value));return row;}));
  const brief=lessonBrief(style);
  const id=brief.goal || (reference?.melody?.check_spots?.length?"transition":result.marker?"pulse":"voicing");
  $("openDrill").hidden=m.quiet||m.clipped;
  text("openDrill","Practice · "+library[id].title);
  $("openDrill").onclick=()=>openAssignment(id,{bpm:brief.bpm},reference?.melody?.check_spots?.[0]);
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
  if(e.type==="pitch"){if(mode==="tuner")pitch(e);else if(mode==="practice" && pitchSteps())checkStepPitch(e);return;}
  if(e.type==="level"){if(mode==="record"){text("recordTime",time(e.seconds));level("recordLevel",e.rms);text("recordStatus",e.peak>.995?"Input too loud · move phone back":"Recording…");}return;}
  if(e.type!=="frame"||mode!=="practice")return;
  level("levelFill",e.rms);last=e;
  if (e.seconds < countIn) {
   text("guidance", e.seconds < 2 ? `Stay quiet · ${Math.ceil(2 - e.seconds)} sec`
    : `Count in · ${Math.ceil((countIn - e.seconds) * bpm / 60)}`);
   return;
  }
  text("remaining",time(Math.ceil(Math.max(0,30-e.seconds+countIn))));text("plucks",e.count);
  if(e.onset){if(pitchSteps()){pitchWindow=performance.now();stablePitch=0;lastMidi=-1;}else guideProgress(e.count);$("pluckLight").classList.add("hit");clearTimeout(flashTimer);flashTimer=setTimeout(()=>$("pluckLight").classList.remove("hit"),90);}
  if(!e.ready){text("liveNumber","—");text("spread","—");text("guidance",e.sincePluck>2?"Play the pattern":"Listening…");return;}
  text("liveNumber",Math.round(e.tempo));text("spread",Math.round(e.spreadMs)+" ms");
  const gap=60000/bpm/subdivision();
  text("guidance",e.peak>.995?"Input too loud · move phone back":e.spreadMs>gap*.18?"Uneven spacing":e.tempo>bpm*1.06?"Faster than target":e.tempo<bpm*.94?"Slower than target":"Even spacing");
 }};
 $("slowGuide").checked=get("fretroom.practice.onePerBeat","yes")==="yes";
 $("slowGuide").onchange=()=>{save("fretroom.practice.onePerBeat",$("slowGuide").checked?"yes":"no");renderLesson();};
 $("pattern").onchange=()=>{pattern=$("pattern").value;assignedSteps=null;assignedCue="";renderLesson();};$("tempo").oninput=()=>{bpm=Number($("tempo").value);renderLesson();};
 for(const [id,delta] of [["slower",-5],["faster",5]])$(id).onclick=()=>{bpm=Math.max(30,Math.min(120,bpm+delta));renderLesson();};
 $("metronome").onchange = () => save("fretroom.click."+pattern, $("metronome").checked ? "on" : "off");
 $("hear").onclick=()=>{const steps=assignedSteps||lessons[pattern].steps;if(steps)hearNotes(steps.map(s=>s.note));else start("example");};$("start").onclick=()=>start("practice");$("stopExample").onclick=stop;$("stop").onclick=stop;
 $("record").onclick=()=>mode==="record"?stop():start("record");$("tune").onclick=()=>mode==="tuner"?stop():start("tuner");
 for(const button of document.querySelectorAll("nav button"))button.onclick=()=>selectTab(button.dataset.tab);
 function chooseTake(id) {
  native()?.stopTakePlayback();
  renderTakes(id);
 }
 $("takes").onchange = () => chooseTake($("takes").value);
 $("tryExample").onclick = () => {
  chooseTake("note-example");
  reveal("takeCard");
 };
 $("play").onclick=()=>{stopReference();native()?.play(selected,playing?-1:position,speed);};
 document.addEventListener("visibilitychange",()=>{if(document.hidden)stopReference();});
 $("seek").oninput=()=>{position=Number($("seek").value);text("playTime",time(position));};$("seek").onchange=()=>{seeking=false;native()?.seek(position);};$("seek").onpointerdown=()=>{seeking=true;};$("seek").onpointercancel=()=>{seeking=false;};
 $("speed").onclick=()=>{speed=speed===1?.75:1;text("speed",speed===1?"1×":"¾×");if(playing)native()?.play(selected,position,speed);};
 $("save").onclick=()=>native()?.save(selected);$("share").onclick=()=>native()?.shareTake(selected);
 $("analyze").onclick=()=>{errors.delete(selected);renderReview();measureSelected();};
 $("saveNotes").onclick=()=>setNotes($("lessonNotes").value.trim());
 $("clearNotes").onclick=()=>{$("lessonGoal").value="";$("shareCue").checked=false;setNotes("");};
 $("importNotes").onclick=()=>native()?.pickNotes ? native().pickNotes(style) : $("notesFile").click();
 $("notesFile").onchange=async()=>{
  const file=$("notesFile").files[0],originalStyle=style;$("notesFile").value="";if(!file)return;
  try{
   if(!/\.(txt|md)$/i.test(file.name)||file.size>65536)throw Error("Choose a .txt or .md file up to 64 KB.");
   const value=new TextDecoder("utf-8",{fatal:true}).decode(await file.arrayBuffer());
   if(value.includes("\0")||value.length>16000)throw Error("Use plain text up to 16,000 characters.");
   $("lessonNotes").value=value;previewGoal();text("notesStatus","File opened. Save notes to apply them.");
  }catch(e){if(originalStyle===style)text("notesStatus",e instanceof TypeError?"Choose a UTF-8 text file.":e.message);}
 };
 displayTeacher();renderLesson();renderStrings();selectTab("record");renderReview();controls();
})();
