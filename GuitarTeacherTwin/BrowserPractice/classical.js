"use strict";
(() => {
  const $=id=>document.getElementById(id), player=$("playback");
  let ready=false,busy=false,take=null,objectURL=null,result=null,loop=null,recorder=null,stream=null,recordTimeout=null;
  const time=seconds=>`${Math.floor(seconds/60)}:${(seconds%60).toFixed(1).padStart(4,"0")}`;
  function status(text,error=false){$("status").textContent=text;$("status").classList.toggle("error",error);$("status").classList.toggle("busy",busy);}
  function controls(){
    for(const id of ["takeFile","referenceDemo","pauseDemo"])$(id).disabled=busy||!!recorder;
    $("analyze").disabled=busy||!!recorder||!ready||!take;
    $("record").disabled=busy||!ready;
  }
  function clearLoop(){loop=null;$("stopLoop").hidden=true;}
  function choose(blob,name,sample=false){
    player.pause();clearLoop();if(objectURL)URL.revokeObjectURL(objectURL);
    take={blob,name,sample};result=null;objectURL=URL.createObjectURL(blob);player.src=objectURL;player.playbackRate=Number($("speed").value);
    $("takeName").textContent=name;$("sampleTag").hidden=!sample;$("takePlayer").hidden=false;$("feedback").hidden=true;
    controls();status(ready?"Ready when you are. Tap Analyze take.":"Open the private practice link to analyze this recording.");
  }
  async function waveform(blob){
    if(blob.size>32*1024*1024)throw new Error("Choose a recording smaller than 32 MB.");
    const context=new AudioContext();
    try{
      const decoded=await context.decodeAudioData(await blob.arrayBuffer());
      if(decoded.duration<2||decoded.duration>60)throw new Error("Choose 2–60 seconds from the opening. A 15–30 second take works well.");
      let best=0,energy=-1;
      for(let channel=0;channel<decoded.numberOfChannels;channel++){
        const data=decoded.getChannelData(channel);let value=0;for(let i=0;i<data.length;i+=32)value+=data[i]*data[i];
        if(value>energy){energy=value;best=channel;}
      }
      const mono=context.createBuffer(1,decoded.length,decoded.sampleRate);mono.copyToChannel(decoded.getChannelData(best),0);
      const offline=new OfflineAudioContext(1,Math.ceil(decoded.duration*22050),22050);
      const source=offline.createBufferSource();source.buffer=mono;source.connect(offline.destination);source.start();
      const rendered=await offline.startRendering(), samples=rendered.getChannelData(0);
      const buffer=new ArrayBuffer(44+samples.length*2),view=new DataView(buffer);
      const ascii=(at,text)=>{for(let i=0;i<text.length;i++)view.setUint8(at+i,text.charCodeAt(i));};
      ascii(0,"RIFF");view.setUint32(4,36+samples.length*2,true);ascii(8,"WAVEfmt ");view.setUint32(16,16,true);
      view.setUint16(20,1,true);view.setUint16(22,1,true);view.setUint32(24,22050,true);view.setUint32(28,44100,true);
      view.setUint16(32,2,true);view.setUint16(34,16,true);ascii(36,"data");view.setUint32(40,samples.length*2,true);
      for(let i=0;i<samples.length;i++){const value=Math.max(-1,Math.min(1,samples[i]));view.setInt16(44+i*2,Math.round(value*(value<0?32768:32767)),true);}
      return new Blob([buffer],{type:"audio/wav"});
    } finally {await context.close();}
  }
  async function analyze(){
    if(busy||!ready||!take)return;
    busy=true;player.pause();clearLoop();controls();status("Preparing your recording…");
    const controller=new AbortController(),timeout=setTimeout(()=>controller.abort(),90000);
    try{
      const audio=await waveform(take.blob);
      status("Following the melody and timing, then preparing your practice plan…");
      const response=await fetch("./api/analyze",{method:"POST",body:audio,headers:{"Content-Type":"audio/wav","X-Fretroom-Sample":String(take.sample)},signal:controller.signal});
      const data=await response.json();if(!response.ok)throw new Error(data.error||"The recording could not be analyzed.");
      result=data;render();busy=false;status("Your feedback is ready. Listen back before deciding what to change.");
      $("feedback").scrollIntoView({behavior:matchMedia("(prefers-reduced-motion: reduce)").matches?"auto":"smooth",block:"start"});
    }catch(error){
      busy=false;status(error.name==="AbortError"?"This take took too long. Please try a shorter recording.":error.message||"The private computer is unavailable. Check that it is awake and on the same Wi-Fi.",true);
    }finally{clearTimeout(timeout);busy=false;controls();$("status").classList.remove("busy");}
  }
  function drawWave(){
    const svg=$("waveform"), ns="http://www.w3.org/2000/svg";svg.replaceChildren();
    const samples=result.waveform||[],width=720/Math.max(1,samples.length);
    samples.forEach((value,index)=>{const rect=document.createElementNS(ns,"rect");const height=Math.max(2,value*76);rect.setAttribute("x",index*width);rect.setAttribute("y",43-height/2);rect.setAttribute("width",Math.max(1,width-1));rect.setAttribute("height",height);rect.setAttribute("rx",1);rect.setAttribute("fill","#73917c");svg.append(rect);});
    for(const moment of result.moments||[]){const line=document.createElementNS(ns,"line");const x=moment.time/result.duration*720;line.setAttribute("x1",x);line.setAttribute("x2",x);line.setAttribute("y1",3);line.setAttribute("y2",83);line.setAttribute("stroke","#963e28");line.setAttribute("stroke-width",3);svg.append(line);}
  }
  function playMoment(moment,repeating){
    loop=repeating?{start:Math.max(0,moment.time-.6),end:Math.min(result.duration,moment.end+.4)}:null;
    player.currentTime=Math.max(0,moment.time-.6);$("stopLoop").hidden=!loop;
    player.play().catch(()=>status("Tap the recording's play button to start audio.",true));
  }
  function render(){
    $("feedback").hidden=false;$("feedbackTitle").textContent=take.sample?"Example practice notes":"Your practice notes";
    const melody=result.melody||{},timing=result.timing||{},recording=result.recording||{};
    $("melodyValue").textContent=melody.status==="recognized"?"Recognized":"Uncertain";
    const shift=melody.transposition_semitones||0;
    $("melodyDetail").textContent=melody.status==="recognized"?(shift?`Reference shifted ${shift>0?"+":""}${shift} semitones to match this take`:`${melody.matched_notes} melody notes matched; estimates, not a grade`):"Try a clear recording from the beginning";
    $("pulseValue").textContent=timing.estimated_bpm?`≈${timing.estimated_bpm} BPM`:"Not clear yet";
    $("spacingValue").textContent=timing.typical_gap_ms?`${timing.typical_gap_ms} ms`:"Not clear yet";
    $("spacingDetail").textContent=timing.spacing_variation_percent==null?"Need more clear plucks":`Typical gap · ${timing.spacing_variation_percent<=8?"little variation":timing.spacing_variation_percent<=18?"some variation":"variable spacing"}`;
    $("recordingLevel").textContent=result.status==="too_quiet"?"Recording is too quiet to measure":recording.clipped_percent>0?"Some peaks reach the digital limit; try placing the phone farther away.":"No clipping detected in this recording.";
    $("seek").max=result.duration;$("seek").value=player.currentTime;$("reviewSpeed").value=$("speed").value;
    $("durationLabel").textContent=time(result.duration);$("listenSummary").textContent=result.summary;drawWave();
    const moments=$("moments");moments.replaceChildren();
    for(const moment of result.moments||[]){
      const card=document.createElement("article");card.className="moment";
      const stamp=document.createElement("span");stamp.className="time";stamp.textContent=time(moment.time);
      const title=document.createElement("strong");title.textContent=moment.label;
      const detail=document.createElement("p");detail.textContent=moment.detail;
      const buttons=document.createElement("div");buttons.className="controls";
      for(const [label,repeating] of [["Play this moment",false],["Loop section",true]]){const button=document.createElement("button");button.textContent=label;button.onclick=()=>playMoment(moment,repeating);buttons.append(button);}
      card.append(stamp,title,detail,buttons);moments.append(card);
    }
    if(!moments.children.length){const p=document.createElement("p");p.className="muted";p.textContent=melody.status==="recognized"?"No obvious note changes or long gaps were flagged. Listen through and choose your own practice focus.":"No reliable listening markers yet. A closer recording may help.";moments.append(p);}
    const coach=result.coach;$("coachSource").textContent=coach.source==="openai"?"AI practice plan":"Practice plan";
    $("coachHeadline").textContent=coach.headline;$("coachObservation").textContent=coach.observation;$("coachCaveat").textContent=coach.caveat;
    $("practiceSteps").replaceChildren(...coach.practice.map(text=>{const li=document.createElement("li");li.textContent=text;return li;}));
    $("coachAvailability").hidden=!coach.availability;$("coachAvailability").textContent=coach.availability||"";
  }
  async function demo(pause){
    if(busy||recorder)return;busy=true;controls();status("Opening the example recording…");
    try{
      const response=await fetch(pause?"./SpanishRomancePauseDemo.wav":"./SpanishRomanceDemo.wav");if(!response.ok)throw new Error("The example recording could not be opened.");
      choose(await response.blob(),pause?"Spanish Romance · inserted-pause example":"Spanish Romance · Alisa Gladyseva",true);
      busy=false;controls();await analyze();
    }catch(error){busy=false;controls();status(error.message,true);}
  }
  function releaseRecorder(){clearTimeout(recordTimeout);stream?.getTracks().forEach(track=>track.stop());stream=null;recorder=null;$("record").textContent="Record a take";$("record").setAttribute("aria-pressed","false");controls();}
  $("record").onclick=async()=>{
    if(recorder){recorder.stop();return;}
    if(busy)return;player.pause();clearLoop();busy=true;controls();status("Allow microphone access to start recording…");
    try{
      stream=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false},video:false});
      const type=["audio/webm;codecs=opus","audio/mp4","audio/webm"].find(type=>MediaRecorder.isTypeSupported(type));
      recorder=new MediaRecorder(stream,type?{mimeType:type}:{});const active=recorder,chunks=[];
      recorder.ondataavailable=event=>{if(event.data.size)chunks.push(event.data);};
      recorder.onstop=()=>{const blob=new Blob(chunks,{type:active.mimeType});releaseRecorder();choose(blob,"Your recorded take");};
      recorder.onerror=()=>{releaseRecorder();status("Recording was interrupted. Please try again.",true);};
      recorder.start();busy=false;$("record").textContent="Finish recording";$("record").setAttribute("aria-pressed","true");controls();status("Recording… Play the opening, then tap Finish recording. Maximum 45 seconds.");
      recordTimeout=setTimeout(()=>{if(recorder?.state==="recording")recorder.stop();},45000);
    }catch{busy=false;releaseRecorder();status("Microphone access is unavailable. Allow it in Chrome or choose a saved recording.",true);}
  };
  $("takeFile").onchange=event=>{const file=event.target.files[0];event.target.value="";if(file)choose(file,file.name);};
  $("analyze").onclick=analyze;$("referenceDemo").onclick=()=>demo(false);$("pauseDemo").onclick=()=>demo(true);
  for(const id of ["speed","reviewSpeed"])$(id).onchange=()=>{player.playbackRate=Number($(id).value);$("speed").value=$(id).value;$("reviewSpeed").value=$(id).value;};
  $("stopLoop").onclick=clearLoop;
  $("feedbackPlay").onclick=()=>{if(player.paused)player.play().catch(()=>status("Tap the recording's play button to start audio.",true));else player.pause();};
  $("seek").oninput=()=>{clearLoop();player.currentTime=Number($("seek").value);};
  for(const event of ["play","pause","ended"])player.addEventListener(event,()=>{$("feedbackPlay").textContent=player.paused?"Play take":"Pause";});
  player.addEventListener("timeupdate",()=>{if(loop&&player.currentTime>=loop.end)player.currentTime=loop.start;$("seek").value=player.currentTime;$("currentTime").textContent=time(player.currentTime);});
  $("saveFeedback").onclick=()=>{
    if(!result)return;
    const text=["Fretroom · Spanish Romance",take.sample?"Example recording":"Your take",new Date().toLocaleString(),"",result.coach.headline,result.coach.observation,"",
      ...result.coach.practice.map((line,i)=>`${i+1}. ${line}`),"",...result.moments.map(moment=>`${time(moment.time)} — ${moment.label}: ${moment.detail}`),"",result.scope||result.summary,result.coach.caveat].join("\n");
    const url=URL.createObjectURL(new Blob([text],{type:"text/plain;charset=utf-8"})),anchor=document.createElement("a");anchor.href=url;anchor.download="Fretroom-Spanish-Romance-feedback.txt";anchor.click();setTimeout(()=>URL.revokeObjectURL(url),1500);
  };
  window.addEventListener("pagehide",()=>{if(recorder?.state==="recording")recorder.stop();stream?.getTracks().forEach(track=>track.stop());player.pause();});
  fetch("./api/status").then(response=>{if(!response.ok)throw new Error();return response.json();}).then(data=>{
    ready=!!data.classical_ready;controls();status(ready?"Choose your take or try an example.":"The private analysis computer is not ready yet.",!ready);
    const canRecord=ready&&!!navigator.mediaDevices?.getUserMedia&&typeof MediaRecorder!=="undefined";
    $("record").hidden=!canRecord;if(canRecord)$("recordingHelp").textContent="Record here, or choose audio from your phone. Your first few notes should be the opening melody.";
  }).catch(()=>{ready=false;controls();status("Open the private Wi-Fi practice link while the demo computer is awake.",true);});
})();
