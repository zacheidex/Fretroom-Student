"use strict";
(() => {
 const emit=(type,fields={})=>window.Fretroom?.event({type,...fields});
 const apple=window.webkit?.messageHandlers?.studentAudio;
 const bundled=window.StudentMedia;
 const db=new Promise((resolve,reject)=>{
  const r=indexedDB.open("FretroomStudentRoom",1);
  r.onupgradeneeded=()=>r.result.createObjectStore("takes",{keyPath:"id"});
  r.onsuccess=()=>resolve(r.result);r.onerror=()=>reject(r.error);
 }).catch(()=>null);
 const sessionTakes=new Map();
 async function store(method,arg){
  const database=await db;
  if(!database){if(method==="put")throw Error("Storage unavailable");return method==="getAll"?[]:null;}
  return new Promise((resolve,reject)=>{
   const tx=database.transaction("takes",method==="put"?"readwrite":"readonly");
   const r=tx.objectStore("takes")[method](...(arg===undefined?[]:[arg]));
   tx.oncomplete=()=>resolve(r.result);tx.onerror=()=>reject(tx.error);tx.onabort=()=>reject(tx.error);
  });
 }
 async function takes(selected){
  const items=new Map((await store("getAll")).map(t=>[t.id,t]));
  for(const [id,t] of sessionTakes)items.set(id,t);
  emit("takes",{takes:[...items.values()].sort((a,b)=>b.created-a.created).map(({id,duration,created})=>({id,duration,created})),selected});
 }
 const getTake=async id=>sessionTakes.get(id)||await store("get",id);
 function wav(chunks,rate,limit=Infinity) {
  const count=Math.min(chunks.reduce((n,c)=>n+c.length,0),limit);
  const data=new ArrayBuffer(44+2*count),v=new DataView(data);
  const str=(i,s)=>{for(let j=0;j<s.length;j++)v.setUint8(i+j,s.charCodeAt(j));};
  str(0,"RIFF");v.setUint32(4,36+count*2,true);str(8,"WAVE");str(12,"fmt ");
  v.setUint32(16,16,true);v.setUint16(20,1,true);v.setUint16(22,1,true);
  v.setUint32(24,rate,true);v.setUint32(28,rate*2,true);v.setUint16(32,2,true);
  v.setUint16(34,16,true);str(36,"data");v.setUint32(40,count*2,true);
  let pos=0;for(const c of chunks){for(let j=0;j<c.length&&pos<count;j++,pos++)v.setInt16(44+2*pos,Math.round(Math.max(-1,Math.min(1,c[j]))*32767),true);if(pos===count)break;}
  return new Blob([data],{type:"audio/wav"});
 }
 let context, session, player, playSerial=0, steel, lastId, currentURL;
 const ctx=()=>context??=new (window.AudioContext||window.webkitAudioContext)();
 const stopPlayer=()=>{
  playSerial++;if(!player)return;
  player.pause();player.removeAttribute("src");player.load();player=null;
  if(currentURL){URL.revokeObjectURL(currentURL);currentURL=null;}
  emit("playback",{id:lastId,playing:false});
 };
 async function play(id,offset,speed){
  stopPlayer();if(offset<0||session)return;
  const serial=playSerial;lastId=id;
  try {
   const src=id==="romance-example"?bundled.romance:id==="metal-example"?bundled.metal:id==="note-example"?bundled.noteStudy:null;
   const take=src?null:await getTake(id);
   if(serial!==playSerial)return;
   const p=new Audio(src||(currentURL=URL.createObjectURL(take.blob)));player=p;
   p.preload="auto";p.playsInline=true;
   const update=()=>{if(player===p)emit("playback",{id,playing:!p.paused,position:p.currentTime});};
   p.onloadedmetadata=()=>{if(player===p)p.currentTime=Math.min(offset,Math.max(0,p.duration-.05));};
   p.ontimeupdate=p.onplaying=update;p.onended=()=>{if(player===p){stopPlayer();emit("playback",{id,playing:false,position:0});}};
   p.playbackRate=speed;await p.play();
  }catch{if(serial===playSerial){stopPlayer();emit("notice",{message:"Playback could not start. Tap Play to try again."});}}
 }
 function sequence(s,guide){
  const ac=ctx(),beat=60/s.bpm, origin=ac.currentTime+.04,limit=guide?12:s.countIn+30;
  const orders={alternate:[0,0,0,0],pima:[0,3,4,5],pami:[0,5,4,3],pimami:[0,3,4,5,4,3],tremolo:[0,5,5,5]};
  const notes=orders[s.pattern],step=guide?beat/s.sub:beat;
  const tick=guide?null:ac.createBuffer(1,Math.round(.032*ac.sampleRate),ac.sampleRate);
  if(tick){const a=tick.getChannelData(0);for(let j=0;j<a.length;j++)a[j]=.22*Math.sin(Math.PI*j/(a.length-1))**2*Math.sin(2*Math.PI*3500*j/ac.sampleRate);}
  const bus=ac.createGain();bus.gain.value=guide ? .8 : 1;bus.connect(ac.destination);s.bus=bus;s.sources=[];
  for(let i=0,t=guide?0:2;t<limit;t+=step,i++){
   const node=ac.createBufferSource();node.buffer=guide?steel:tick;node.connect(bus);
   if(guide)node.start(origin+t,notes[i%notes.length]*2,Math.min(1.8,limit-t));else node.start(origin+t);
   s.sources.push(node);
  }
 }
 function clearAudio(s){
  clearTimeout(s.timer);
  if(s.stream)s.stream.getTracks().forEach(t=>t.stop());
  if(s.proc){s.proc.onaudioprocess=null;s.proc.disconnect();s.input.disconnect();s.mute.disconnect();}
  if(s.bus){s.bus.disconnect();for(const node of s.sources){try{node.stop();}catch{}}}
  if(s.apple)apple.postMessage({action:"stop",token:s.token});
 }
 let serial=0;
 let finishing=null;
 function finish(){
  if(!finishing)finishing=finishCurrent().finally(()=>{finishing=null;});
  return finishing;
 }
 async function finishCurrent(){
  const s=session;if(!s)return;
  session=null;clearAudio(s);
  if(s.mode==="record"){
   if(s.total>0){
    const t={id:"take-"+Date.now()+"-"+s.token,created:Date.now(),duration:s.total/s.rate,
     blob:wav(s.chunks,s.rate),rate:s.rate,novelty:s.pulse.novelty,tonalFraction:s.pulse.tonalFraction,hits:s.pulse.hits.filter(x=>x<30),
     peak:s.peak,rms:Math.sqrt(s.energy/Math.max(1,s.measured))};
    let saved=true;
    try{await store("put",t);}catch{sessionTakes.set(t.id,t);saved=false;}
    await takes(t.id);if(!saved)emit("notice",{message:"Storage unavailable. Use Save to Files before closing this room."});
   }
   emit("recordEnded");
  }
  emit("stopped");
 }
 function ingest(s,pcm,rate){
  if(session!==s)return;
  if(!s.rate){
   s.rate=rate;s.pulse=new RoomPulse(rate,s.mode==="practice"?s.countIn:0,s.click,s.pattern==="alternate");
   if(s.mode==="tuner")s.tracker=new GuitarEar.Tracker(rate);
   if(s.click)sequence(s,false);
   emit("started",{mode:s.mode,countIn:s.countIn,metronome:s.click});
  }
  const start=s.total/rate;s.total+=pcm.length;const sec=s.total/rate;
  let energy=0,peak=0;for(const x of pcm){energy+=x*x;peak=Math.max(peak,Math.abs(x));}
  const rms=Math.sqrt(energy/pcm.length);
  if(s.mode==="record"){
   s.chunks.push(pcm.slice());
   if(start<30){const use=pcm.subarray(0,Math.min(pcm.length,Math.round((30-start)*rate)));
    s.pulse.consume(use);for(const x of use){s.energy+=x*x;s.peak=Math.max(s.peak,Math.abs(x));}s.measured+=use.length;}
   emit("level",{seconds:sec,rms,peak});if(sec>=300)void finish();return;
  }
  if(s.mode==="tuner"){
   // Use a settled pitch in a recent window so a held string continues to update.
   const tracker=s.tracker;

   const ring=s.pitchRing??=new Float32Array(640*tracker.stride);
   for(const x of pcm){ring[s.pitchIndex%ring.length]=x;s.pitchIndex++;}
   if(sec-s.sent>=.085){
    const decimated=Array.from({length:640},(_,i)=>ring[((s.pitchIndex-(640-i)*tracker.stride)%ring.length+ring.length)%ring.length]);
    const p=rms>.0015?tracker.estimate(decimated,0):null;
    emit("pitch",{hz:p===null?0:GuitarEar.frequency(p),clarity:p===null?0:1,rms});s.sent=sec;
   }
   return;
  }
  const n=s.pulse.hits.length;s.pulse.consume(pcm);
  const hits=s.pulse.hits,onset=hits.length>n;
  if(onset||sec-s.sent>=.055){
   const gaps=hits.slice(1).map((h,i)=>h-hits[i]),recent=gaps.slice(-12);
   const stats=g=>{const mid=RoomMedian(g);return {tempo:mid?60/mid/s.sub:0,spread:g.length?1000*g.reduce((a,x)=>a+Math.abs(x-mid),0)/g.length:0};};
   const near=stats(recent),all=stats(gaps),since=sec-(hits.at(-1)??-100);
   emit("frame",{seconds:sec,rms,peak,count:hits.length,ready:recent.length>=7&&since<2,onset,
    sincePluck:since,tempo:near.tempo,spreadMs:near.spread,overallTempo:all.tempo,overallSpread:all.spread});s.sent=sec;
  }
  if(sec>=s.countIn+30)void finish();
 }
 async function start(mode,pattern="pima",bpm=60,click=false){
  if(session||finishing)return;stopPlayer();
  const s={mode,pattern,bpm,click,sub:pattern==="pimami"?3:4,countIn:mode==="practice"?2+(click?120/bpm:0):0,
   token:++serial,chunks:[],energy:0,measured:0,peak:0,total:0,rate:0,sent:0,pitchIndex:0};session=s;
  try{
   const ac=ctx();await ac.resume();if(session!==s)return;
   if(mode==="example"){
    if(!steel){const data=Uint8Array.from(atob(bundled.steel),c=>c.charCodeAt(0));steel=await ac.decodeAudioData(data.buffer);}
    if(session!==s)return;sequence(s,true);emit("started",{mode,countIn:0});s.timer=setTimeout(finish,12100);return;
   }
   if(apple){s.apple=true;apple.postMessage({action:"start",token:s.token});return;}
   if(!navigator.mediaDevices?.getUserMedia)throw Error("For microphone access, open this file on your laptop or use the iOS app or an HTTPS studio.");
   const stream=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false}});
   if(session!==s){stream.getTracks().forEach(t=>t.stop());return;}
   s.stream=stream;s.input=ac.createMediaStreamSource(stream);s.proc=ac.createScriptProcessor(2048,1,1);
   s.mute=ac.createGain();s.mute.gain.value=0;s.input.connect(s.proc);s.proc.connect(s.mute);s.mute.connect(ac.destination);
   s.proc.onaudioprocess=e=>ingest(s,e.inputBuffer.getChannelData(0),ac.sampleRate);
   stream.getAudioTracks()[0].onended=()=>{if(session===s)void finish();};
  }catch(e){if(session===s){await finish();emit("error",{message:e.name==="NotAllowedError"?"Microphone permission was declined. Allow access and try again.":e.message});}}
 }
 window.roomAppleAudio=(token,encoded,rate)=>{
  const s=session;if(!s||s.token!==token)return;
  if(!encoded){void finish().then(()=>emit("notice",{message:"Microphone stopped. Check microphone access in Settings."}));return;}
  const raw=atob(encoded),pcm=new Float32Array(raw.length/2);
  for(let i=0;i<pcm.length;i++){const x=raw.charCodeAt(2*i)|(raw.charCodeAt(2*i+1)<<8);pcm[i]=(x>=32768?x-65536:x)/32768;}
  ingest(s,pcm,rate);
 };
 async function exportTake(id,share){
  try{
   const t=await getTake(id),file=new File([t.blob],id+".wav",{type:"audio/wav"});
   if(apple){const reader=new FileReader();reader.onload=()=>apple.postMessage({action:"export",data:reader.result.split(",")[1]});reader.readAsDataURL(file);return;}
   if(share && navigator.canShare?.({files:[file]})){await navigator.share({files:[file]});return;}
   const a=document.createElement("a");a.href=URL.createObjectURL(file);a.download=file.name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),5000);
  }catch(e){if(e.name!=="AbortError")emit("notice",{message:"Export could not be completed."});}
 }
 const reviewJobs=new Map();let reviewId=0;
 window.roomAppleReviewResult=(id,result,error)=>{
  const job=reviewJobs.get(id);if(!job)return;
  clearTimeout(job.timer);reviewJobs.delete(id);if(error)job.reject(Error(error));else job.resolve(result);
 };
 async function appleReview(blob,address,teachers,lesson){
  const reader=new FileReader();
  const encoded=await new Promise((resolve,reject)=>{reader.onload=()=>resolve(reader.result.split(",")[1]);reader.onerror=reject;reader.readAsDataURL(blob);});
  return new Promise((resolve,reject)=>{
   const id=++reviewId,timer=setTimeout(()=>{reviewJobs.delete(id);reject(Error("The private studio timed out."));},190000);
   reviewJobs.set(id,{resolve,reject,timer});apple.postMessage({action:"review",id,address,teachers,...(lesson?{lesson}:{}),audio:encoded});
  });
 }
 window.studioConnected=()=> (location.pathname.endsWith("/studio.html") && /^https?:$/.test(location.protocol)) ||
  !!(apple && document.getElementById("studioAddress")?.value.trim());
 async function measureTake(id){
  try{
   const t=await getTake(id);
   if(!t)throw Error("This recording could not be opened.");
   const data=new DataView(await t.blob.slice(44,44+30*t.rate*2).arrayBuffer());
   const pcm=new Float32Array(data.byteLength/2);
   let clipped=0, energy=0;
   for(let i=0;i<pcm.length;i++){
    const x=data.getInt16(i*2,true)/32768;pcm[i]=x;energy+=x*x;if(Math.abs(x)>=.995)clipped++;
   }
   let tonalFraction=t.tonalFraction,hits=t.hits,novelty=t.novelty;
   if(!novelty || !Number.isFinite(tonalFraction)){const detector=new RoomPulse(t.rate,0);detector.consume(pcm);tonalFraction=detector.tonalFraction;hits=detector.hits;novelty=detector.novelty;}
   const take={tonalFraction,novelty,duration:pcm.length/t.rate,hits,rms:Math.sqrt(energy/pcm.length),
    levels:GuitarStudio.levels(pcm,t.rate),clipFraction:clipped/pcm.length};
   emit("studioMeasurement",{id,take});
  }catch(e){emit("measureError",{id,message:e.message||"This recording could not be opened."});}
 }
 async function analyze(id,teachers,lesson=""){
  emit("analysisStarted",{id});
  try{
   const t=await getTake(id);let result;
   const here=location.pathname.endsWith("/studio.html") && /^https?:$/.test(location.protocol);
   const address=apple ? document.getElementById("studioAddress").value.trim() : "";
   if(here || address){
    const clip=new Blob([t.blob.slice(44,44+Math.round(30*t.rate)*2)]);
    const header=await t.blob.slice(0,44).arrayBuffer(),v=new DataView(header);
    v.setUint32(4,clip.size+36,true);v.setUint32(40,clip.size,true);
    const wavOpening=new Blob([header,clip],{type:"audio/wav"});
    if(address)result=await appleReview(wavOpening,address,teachers,lesson);
    else {
    const res=await fetch(teachers.startsWith("listen-")?"./api/listen":"./api/analyze",{method:"POST",headers:{"Content-Type":"audio/wav","X-Fretroom-Teachers":teachers,...(lesson?{"X-Fretroom-Lesson":lesson}:{})},body:wavOpening});
    const data=await res.json();if(!res.ok)throw Error(data.error||"The studio could not review this take.");result=data;
    }
   }else throw Error("Connect a studio to compare the melody.");
   emit("analysis",{id,request:teachers,result,persisted:{}});
  }catch(e){emit("analysisError",{id,request:teachers,message:e.message||"Review could not be completed."});}
 }
 window.roomFinish=async()=>{await finish();stopPlayer();};
 window.roomImport=async file=>{
  if(session || !file)return;
  try{
   if(file.size>75_000_000)throw Error("Choose an audio file smaller than 75 MB.");
   const ac=ctx();await ac.resume();
   const buffer=await ac.decodeAudioData(await file.arrayBuffer());
   if(buffer.duration<2 || buffer.duration>300)throw Error("Choose a recording between 2 seconds and 5 minutes.");
   const mono=new Float32Array(buffer.length);
   let strongest=0,maxEnergy=-1;
   for(let ch=0;ch<buffer.numberOfChannels;ch++){
    const channel=buffer.getChannelData(ch);let energy=0;
    for(let i=0;i<channel.length;i+=8)energy+=channel[i]*channel[i];
    if(energy>maxEnergy){maxEnergy=energy;strongest=ch;}
   }
   mono.set(buffer.getChannelData(strongest));
   const rate=buffer.sampleRate, opening=mono.subarray(0,rate*30),pulse=new RoomPulse(rate,0);
   pulse.consume(opening);
   let energy=0,peak=0;for(const x of opening){energy+=x*x;peak=Math.max(peak,Math.abs(x));}
   const t={id:"import-"+Date.now()+"-"+(++serial),created:Date.now(),duration:buffer.duration,
    blob:wav([mono],rate),rate,novelty:pulse.novelty,tonalFraction:pulse.tonalFraction,hits:pulse.hits,peak,rms:Math.sqrt(energy/opening.length)};
   let persisted=true;try{await store("put",t);}catch{sessionTakes.set(t.id,t);persisted=false;}
   await takes(t.id);
   if(!persisted)emit("notice",{message:"This import is available for this session."});
  }catch(e){emit("notice",{message:e.message||"Choose a supported audio file."});}
 };
 window.FretroomNative={takes,play,measureTake,seek(time){if(player)player.currentTime=time;},stopTakePlayback:stopPlayer,
  start:(p,b,example,click)=>start(example?"example":"practice",p,b,click),tune:()=>start("tuner"),record:()=>start("record"),
  stop:()=>{void finish();stopPlayer();},save:id=>exportTake(id,false),shareTake:id=>exportTake(id,true),savedReview:()=>null,analyze,analyzeLesson:analyze};
 document.addEventListener("visibilitychange",()=>{if(document.hidden){void finish();stopPlayer();}});
})();
