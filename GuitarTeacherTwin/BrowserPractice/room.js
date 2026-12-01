"use strict";
(() => {
  const $ = id => document.getElementById(id);
  const text = (en, zh, ko) => ({en, zh, ko});
  const words = {
    sampleTitle:text("Try a sample take","体验示例演奏","샘플 연주 체험"),
    sampleHint:text("No guitar needed. Analyze a recording with a wrong note and a late attack, then try the lesson yourself.","无需吉他。分析一段有错音和拖拍的录音，再亲自练习。","기타 없이도 가능해요. 틀린 음과 늦은 박자가 있는 녹음을 분석한 뒤 직접 연습해 보세요."),
    sampleAction:text("Analyze sample recording","分析示例录音","샘플 녹음 분석"),
    sampleNotice:text("Sample recording — these results demonstrate the feedback and are not your own performance.","示例录音：这些结果用于展示讲评，并非你的演奏成绩。","샘플 녹음 결과이며 본인의 연주 성적이 아닙니다."),
    room:text("Practice room","练习室","연습실"), open:text("Open course","打开课程","코스 열기"),
    chordTitle:text("Chord assignment","和弦作业","코드 과제"),
    turnIn:text("Return this assignment","交回这份作业","과제 제출"),
    studentName:text("Name or nickname for your teacher","老师用来辨认你的名字或昵称","선생님이 볼 이름 또는 별명"),
    saveReturn:text("Download assignment result","下载作业结果","과제 결과 다운로드"),
    returned:text("Send the .fretreview file to your teacher. They can open it in the course.","请将 .fretreview 文件发给老师，对方可以在对应课程中查看。",".fretreview 파일을 선생님에게 보내세요. 해당 코스에서 확인할 수 있어요."),
    twin:text("Digital twin","教师分身","교사 트윈"), teachCue:text("Your teacher’s cue","老师的口令","선생님의 한마디"),
    play:text("Hear example","听示范","시범 듣기"), stop:text("Stop example","停止示范","시범 정지"),
    listen:text("Start listening","开始听我弹","연주 시작"), finish:text("Finish take","结束并讲评","연습 마치기"),
    cancel:text("Cancel","取消","취소"), tempo:text("Tempo","速度","빠르기"),
    fileTitle:text("Practice from a recording","用录音跟练","녹음으로 연습"),
    fileHint:text("Choose up to 60 seconds of single-note guitar.","选择一段 60 秒以内的吉他单音录音。","60초 이내의 기타 단음 녹음을 선택하세요."),
    analyze:text("Choose audio","选择录音","오디오 선택"), review:text("Take review","练习讲评","연습 피드백"),
    pitch:text("Pitch accuracy","音高准确率","음정 정확도"), rhythm:text("Rhythm accuracy","节奏准确率","박자 정확도"),
    slow:text("Try it slower","放慢重练","느리게 다시 연습"), send:text("Share review","发送讲评","피드백 공유"),
    ready:text("Play each note separately. Your first note sets the first beat.","逐个拨弦。第一个音确定起拍。","한 음씩 연주하세요. 첫 음이 첫 박의 기준이에요."),
    asking:text("Allow access to your microphone to begin.","请允许访问麦克风后开始弹奏。","마이크 접근을 허용한 뒤 연주하세요."),
    listening:text("Listening for your first note…","正在听第一个音…","첫 음을 기다리고 있어요…"),
    heard:text("Heard","听到","감지"), analyzing:text("Listening to the recording…","正在分析录音…","녹음을 분석하고 있어요…"),
    noAudio:text("No clear notes were heard. Play one string at a time and try again.","没有听到清晰音符。请每次拨一根弦，再试一次。","또렷한 음이 없어요. 한 줄씩 연주하고 다시 시도하세요."),
    micError:text("Microphone access is unavailable. Allow it in your browser, open the room over HTTPS, or choose an audio file.","麦克风暂不可用。请允许浏览器访问、用 HTTPS 打开练习室，或选择录音文件。","마이크를 사용할 수 없어요. 브라우저 접근을 허용하거나 HTTPS로 열거나 녹음 파일을 선택하세요."),
    fileError:text("Choose a supported audio recording, up to 60 seconds and 32 MB.","请选择支持的录音格式，最长 60 秒、最大 32 MB。","지원하는 오디오 파일을 선택하세요. 최대 60초, 32MB예요."),
    packError:text("This file is not a valid Fretroom course pack.","无法读取这份 Fretroom 课程包。","올바른 Fretroom 코스 팩을 선택하세요."),
    waiting:text("Opening audio…","正在打开音频…","오디오를 여는 중이에요…"), playbackError:text("Audio could not start. Check the browser’s sound settings.","无法播放。请检查浏览器的声音设置。","재생할 수 없어요. 브라우저 소리 설정을 확인하세요."),
    match:text("In tune","音高准确","음정 정확"), missed:text("Missed","漏弹","누락"), onBeat:text("On beat","踩点准确","박자 정확"),
    late:text("ms late","毫秒晚","ms 늦음"), early:text("ms early","毫秒早","ms 빠름"),
    pitchFocus:text("Pitch & clarity","音准与清晰度","음정과 선명도"), rhythmFocus:text("Rhythm & groove","节奏与律动","리듬과 그루브"),
    earFocus:text("Melody by ear","听奏与音程","귀로 듣는 선율"), echo:text("Listen & echo","先听再弹","듣고 따라 연주"),
    echoCue:text("Hear the example, hum it once, then play it from memory.","先听示范，哼一遍，再凭记忆弹出来。","시범을 듣고 한 번 흥얼거린 뒤 기억해서 연주하세요."),
    reveal:text("Reveal notes","查看音符提示","음표 힌트 보기"), hide:text("Hide notes","收起音符","음표 숨기기"),
    original:text("Hear teacher’s original recording","听老师的原声示范","선생님의 원음 듣기"), stopOriginal:text("Stop recording","停止原声","원음 정지"),
    intervals:text("Intervals matched","音程正确率","음정 간격 일치"), goal:text("Course goal","课程达标目标","코스 목표"),
    met:text("Goal met","已达标","목표 달성"), working:text("Keep practicing","继续练习","계속 연습"),
    withHint:text("Note hint used","已查看音符提示","음표 힌트 사용"), byEar:text("No note hint used","未查看音符提示","음표 힌트 미사용"),
    expressionFocus:text("Touch & phrasing","力度与乐句","터치와 프레이징"), done:text("Review ready.","讲评已生成。","피드백이 준비됐어요."),
    downloaded:text("Review saved as a text file.","讲评已存为文本，可发给老师。","피드백을 텍스트 파일로 저장했어요."),
    handedOff:text("Review shared.","已分享讲评。","피드백을 공유했어요."),
    praise:text("Your notes and timing match the demonstration. Keep the spacing as you increase the tempo.","音高和节拍都跟上了示范。提速时也保持相同的音与音间隔。","음정과 타이밍이 시범과 맞아요. 속도를 올려도 음 사이 간격을 유지하세요."),
    lesson:text("Lesson","课节","레슨")
  };
  const defaultNotes = [40,45,50,55,59,64].map((midi,beat) => ({midi,beat}));
  const defaultPack = {version:1,courseID:"first-steps",title:text("Acoustic foundations","原声吉他入门","어쿠스틱 기초"),
    teacher:{id:"jun",name:text("Jun Park","朴俊","박준"),focus:"pitch",retryPercent:85,cue:text("Find the note, let it ring, then connect it to the next.","先把一个音弹清楚，听它响起来，再连到下一个。","먼저 한 음을 또렷하게 낸 뒤 다음 음과 이어 보세요.")},
    lessons:[{id:"open",family:"warmup",title:text("Open-string warm-up","空弦热身","개방현 워밍업"),bpm:60,notes:defaultNotes,
      instruction:text("Play each open string once, from the thickest to the thinnest.","从最粗的六弦到最细的一弦，每根空弦弹一次。","가장 굵은 줄부터 얇은 줄까지 개방현을 한 번씩 연주하세요.")}]};
  let initial = null;
  try { initial = JSON.parse($("includedCourse").textContent); } catch {}
  let pack = GuitarEar.validate(initial) ? initial : defaultPack;
  const originalTeacher = pack.teacher.id;
  const sampleAudio = $("sampleTake")?.textContent.trim();
  if ($("sampleTools")) $("sampleTools").hidden=!sampleAudio;
  let language = "en";
  try { const saved = localStorage.getItem("fretroom.language"); if (["en","zh","ko"].includes(saved)) language=saved; } catch {}
  let lessonIndex=0, bpm=pack.lessons[0].bpm, result=null, mode="idle", statusKey="ready";
  let generation=0, context=null, stream=null, processor=null, timeout=null, exampleEnd=0;
  let tracker=null, hits=[], displayNote=null;
  const lesson = () => pack.lessons[lessonIndex];
  const t = (key,lang=language) => words[key][lang];
  let revealed=false, usedHint=false;
  const isEcho=()=>pack.practiceStyle==="echo";
  const target=()=>pack.masteryTarget ?? 82;
  function resetHint(){revealed=false;usedHint=false;}

  function controls() {
    if ($("sample")) $("sample").disabled=mode!=="idle";
    $("listen").textContent = t(mode==="live" ? "finish" : mode==="opening" ? "cancel" : "listen");
    $("example").textContent = t(mode==="example" ? "stop" : "play");
    $("example").disabled = ["file","opening","live"].includes(mode);
    $("original").textContent=t(mode==="original" ? "stopOriginal" : "original");
    $("original").disabled=$("example").disabled;
    $("noteHint").disabled=mode==="file";
    $("listen").disabled = mode==="file";
    for (const id of ["lesson","bpm","recording","packFile"]) $(id).disabled=mode !== "idle";
    $("status").textContent = displayNote ? t("heard")+" "+(isEcho()&&!revealed ? hits.length : displayNote+" · "+hits.length) : t(statusKey);
  }
  function render() {
    document.documentElement.lang = {en:"en",zh:"zh-Hans",ko:"ko"}[language];
    document.title = "Fretroom · " + t("room");
    $("lang").value = language;
    document.querySelectorAll("[data-i]").forEach(node => {node.textContent=t(node.dataset.i);});
    const l=lesson();
    $("teacherName").textContent=pack.teacher.name[language];
    $("focus").textContent=t(pack.teacher.focus+"Focus");
    $("portrait").hidden=pack.teacher.id!==originalTeacher || $("portrait").dataset.failed==="1";
    $("courseName").textContent=pack.title[language];
    $("lesson").replaceChildren(...pack.lessons.map((item,i) => new Option((i+1)+". "+item.title[language],i)));
    $("lesson").value=lessonIndex; $("lesson").setAttribute("aria-label",t("lesson"));
    $("lessonName").textContent=l.title[language]; $("directions").textContent=l.instruction[language];
    $("target").textContent=t("goal")+" · "+target()+"%";
    $("earTools").hidden=!isEcho(); $("notes").hidden=isEcho() && !revealed;
    $("noteHint").textContent=t(revealed?"hide":"reveal"); $("noteHint").setAttribute("aria-expanded",String(revealed));
    $("original").hidden=!l.recordingID;
    $("cue").textContent=pack.teacher.cue[language]; $("assignment").textContent=pack.assignmentNote || "";
    $("assignment").hidden=!pack.assignmentNote;
    $("chordTask").hidden=!pack.chordSequence?.length;
    $("chordRoute").textContent=(pack.chordSequence || []).join(" → ");
    $("bpm").value=bpm; $("tempo").value=bpm+" BPM";
    $("notes").replaceChildren(...l.notes.map((v,i) => {
      const tile=document.createElement("span"), num=document.createElement("small");
      num.textContent=i+1; tile.append(num,document.createTextNode(GuitarEar.noteName(v.midi))); return tile;
    }));
    controls(); renderReview();
  }
  $("portrait").addEventListener("error",() => { $("portrait").hidden=true; $("portrait").dataset.failed="1"; });
  function stop(key="ready") {
    generation++;
    clearTimeout(timeout); timeout=null;
    if (processor) {processor.disconnect(); processor=null;}
    stream?.getTracks().forEach(track => track.stop()); stream=null;
    const old=context; context=null;
    if (old && old.state !== "closed") old.close().catch(()=>{});
    mode="idle"; displayNote=null; statusKey=key; controls();
  }
  const makeContext = (silent=false) => {
    const Context=window.AudioContext || window.webkitAudioContext;
    return silent && "setSinkId" in Context.prototype ? new Context({sinkId:{type:"none"}}) : new Context();
  };

  async function play() {
    if (mode==="example") {stop(); return;}
    stop("waiting"); const token=generation;
    try {
      mode="example"; controls(); const ctx=makeContext(); context=ctx; await ctx.resume();
      if (token!==generation) return;
      const start=ctx.currentTime+0.055, beat=60/bpm, notes=lesson().notes;
      const levels=notes.map(x=>x.level).filter(n=>n>0).sort((a,b)=>a-b), median=levels[Math.floor(levels.length/2)] || 1;
      notes.forEach((note,i) => {
        const time=start+note.beat*beat, gap=(notes[i+1]?.beat-note.beat)*beat;
        const duration=Math.max(0.05, Math.min(0.9,Number.isFinite(gap) ? gap*0.86 : beat));
        const gain=ctx.createGain(), amplitude=0.28*(note.level || median)/(levels.at(-1) || 1);
        gain.gain.setValueAtTime(0.0001,time);gain.gain.exponentialRampToValueAtTime(amplitude,time+0.009);
        gain.gain.exponentialRampToValueAtTime(0.0001,time+duration);gain.connect(ctx.destination);
        const osc=ctx.createOscillator(); osc.type="triangle"; osc.frequency.value=GuitarEar.frequency(note.midi);
        osc.connect(gain); osc.start(time); osc.stop(time+duration+0.01);
        exampleEnd=time+duration;
      });
      timeout=setTimeout(()=>{if(token===generation)stop();},(exampleEnd-ctx.currentTime)*1000+70);
    } catch { if(token===generation)stop("playbackError"); }
  }

  async function playOriginal() {
    if(mode==="original"){stop();return;}
    const id=lesson().recordingID;
    if(!id)return;
    stop("waiting");const token=generation;
    try {
      mode="original";controls();
      const ctx=makeContext();context=ctx;
      const [,bytes]=await Promise.all([ctx.resume(),GuitarEar.verifiedRecording(pack.recordings[id],id)]);
      if(token!==generation)return;
      const buffer=await ctx.decodeAudioData(bytes.buffer);
      if(token!==generation)return;
      if(buffer.duration<=0 || buffer.duration>61 || buffer.numberOfChannels!==1)throw new Error();
      const source=ctx.createBufferSource();source.buffer=buffer;source.connect(ctx.destination);
      source.onended=()=>{if(token===generation)stop();};
      source.start();
    } catch {if(token===generation)stop("playbackError");}
  }

  function takeID() {
    if(crypto.randomUUID) return crypto.randomUUID();
    const bytes=crypto.getRandomValues(new Uint8Array(16));
    bytes[6]=(bytes[6]&15)|64;
    bytes[8]=(bytes[8]&63)|128;
    const hex=Array.from(bytes,b=>b.toString(16).padStart(2,"0")).join("");
    return [hex.slice(0,8),hex.slice(8,12),hex.slice(12,16),hex.slice(16,20),hex.slice(20)].join("-");
  }
  function finish(sample=false) {
    const captured=hits.slice();
    stop(captured.length ? "done" : "noAudio");
    if (!captured.length) return;
    const assessment=GuitarEar.assess(lesson().notes,captured,bpm), targetPercent=target();
    result={id:takeID(),assessment,bpm,when:new Date(),sample,targetPercent,goalMet:GuitarEar.meetsGoal(assessment,lesson(),pack.teacher.focus,targetPercent),
      usedNoteHint:isEcho() ? usedHint : undefined};
    resetHint();render(); $("review").scrollIntoView({block:"start",behavior:"smooth"});
  }
  function consume(samples,rate) {
    const detected=tracker.consume(samples);
    if (detected.length) {
      hits.push(...detected); displayNote=GuitarEar.noteName(detected.at(-1).pitch); controls();
    }
    return hits.length>=512 || (hits.length && tracker.processed/tracker.rate-hits[0].time >= (lesson().notes.at(-1).beat+1.4)*60/bpm);
  }

  async function listen() {
    if (mode==="live") {finish();return;}
    if (mode==="opening") {stop();return;}
    stop("asking"); const token=generation;
    mode="opening"; result=null; render();
    try {
      if (!navigator.mediaDevices?.getUserMedia) throw new Error();
      const obtained=await navigator.mediaDevices.getUserMedia({audio:{echoCancellation:false,noiseSuppression:false,autoGainControl:false},video:false});
      if (generation!==token) { obtained.getTracks().forEach(track=>track.stop());return; }
      stream=obtained;
      const ctx=makeContext(true);context=ctx;await ctx.resume();
      if(generation!==token)return;
      const source=ctx.createMediaStreamSource(stream), mute=ctx.createGain();mute.gain.value=0;mute.connect(ctx.destination);
      tracker=new GuitarEar.Tracker(ctx.sampleRate);hits=[];
      const onSamples = samples => { if (generation===token && mode==="live" && consume(samples,ctx.sampleRate)) finish(); };
      if (ctx.audioWorklet && typeof AudioWorkletNode!=="undefined") {
        const worklet='class FretroomInput extends AudioWorkletProcessor {constructor(){super();this.buf=new Float32Array(1024);this.i=0;}process(inputs){const x=inputs[0]?.[0];if(x)for(const v of x){this.buf[this.i++]=v;if(this.i===1024){this.port.postMessage(this.buf);this.i=0;}}return true;}}registerProcessor("fretroom-input",FretroomInput);';
        const url=URL.createObjectURL(new Blob([worklet],{type:"text/javascript"}));
        try { await ctx.audioWorklet.addModule(url); } finally { URL.revokeObjectURL(url); }
        if(generation!==token)return;
        processor=new AudioWorkletNode(ctx,"fretroom-input");processor.port.onmessage=e=>onSamples(e.data);
      } else {
        processor=ctx.createScriptProcessor(2048,1,1);
        processor.onaudioprocess=e=>onSamples(e.inputBuffer.getChannelData(0));
      }
      source.connect(processor);processor.connect(mute);
      mode="live";statusKey="listening";controls();
      stream.getAudioTracks()[0].onended=()=>{if(token===generation)finish();};
      timeout=setTimeout(()=>{if(token===generation)finish();},110000);
    } catch { if(generation===token)stop("micError"); }
  }

  async function analyzeFile(file, sample=false) {
    if (!file) return;
    stop("analyzing"); const token=generation;
    mode="file";result=null;hits=[];render();
    try {
      if(file.size>32*1024*1024) throw new Error();
      const ctx=makeContext();context=ctx;
      const buffer=await ctx.decodeAudioData(await file.arrayBuffer());
      if(token!==generation)return;
      if(buffer.duration>60.05 || !buffer.length)throw new Error();
      let channel=0,best=-1;
      for(let c=0;c<buffer.numberOfChannels;c++){
        const data=buffer.getChannelData(c);let level=0;
        for(let i=0;i<data.length;i+=32)level+=data[i]*data[i];
        if(level>best){channel=c;best=level;}
      }
      tracker=new GuitarEar.Tracker(buffer.sampleRate);
      const data=buffer.getChannelData(channel);
      for(let i=0;i<data.length;i+=16384){
        hits.push(...tracker.consume(data.subarray(i,i+16384)));
        if(hits.length>=512)break;
        if(i%131072===0){await new Promise(resolve=>setTimeout(resolve,0));if(token!==generation)return;}
      }
      finish(sample);
    } catch {if(token===generation)stop("fileError");}
  }

  function timing(row,lang=language) {
    if (row.delta===null) return "";
    if (row.timeOK) return t("onBeat",lang);
    return Math.round(Math.abs(row.delta)*1000)+" "+t(row.delta<0 ? "early" : "late",lang);
  }
  function adviceFor(a,lang=language) {
    const say=(en,zh,ko)=>text(en,zh,ko)[lang];
    const pitches=a.rows.filter(x=>!x.pitchOK);
    const timingIssues=a.rows.filter(x=>x.delta!==null && !x.timeOK).sort((a,b)=>Math.abs(b.delta)-Math.abs(a.delta));
    const accents=a.rows.filter(x=>Math.abs(x.accent)>=4).sort((a,b)=>Math.abs(b.accent)-Math.abs(a.accent));
    if(pack.teacher.focus==="ear") {
      const move=a.intervals.find(x=>x.heard!==null && x.heard!==x.expected);
      if(move){
        const direction=n=>{
          const d=Math.abs(n);
          if(!n)return say("the same pitch","保持同音","같은 음");
          return say((n>0?"up ":"down ")+d+(d===1?" semitone":" semitones"),(n>0?"上行 ":"下行 ")+d+" 个半音","반음 "+d+"개 "+(n>0?"위":"아래"));
        };
        const i=move.index,j=i+1,goal=direction(move.expected),heard=direction(move.heard);
        return say("From note "+i+" to "+j+", the example goes "+goal+". You played "+heard+". Hum the pair and try again.",
          "第 "+i+" 到第 "+j+" 音，示范"+goal+"，你弹成了"+heard+"。先唱这两个音，再弹一次。",
          i+"번째에서 "+j+"번째 음으로 시범은 "+goal+", 연주는 "+heard+"였어요. 두 음을 노래한 뒤 연주하세요.");
      }
      if(a.intervalScore===100 && Math.round(a.rows[0].hit.pitch)!==a.rows[0].target.midi){
        const first=GuitarEar.noteName(a.rows[0].target.midi);
        return say("The intervals match. Start on "+first+" to play in the same key.","音程都对了。从 "+first+" 起音，把旋律移回示范的调。","음정 간격이 모두 맞아요. "+first+"에서 시작해 시범과 같은 조로 연주하세요.");
      }
    }
    if (pack.teacher.focus==="expression" && accents.length) {
      const row=accents[0], n=row.index+1;
      return row.accent>0 ? say("Use a lighter attack on note "+n+" to match the example.","第 "+n+" 音比示范突出，请轻拨一点。",n+"번째 음은 시범보다 세요. 조금 가볍게 연주하세요.")
        : say("Bring out note "+n+" as your teacher does.","把第 "+n+" 音像示范那样弹得突出一些。",n+"번째 음을 선생님처럼 조금 더 강조하세요.");
    }
    if (timingIssues.length && (pack.teacher.focus==="rhythm" || !pitches.length)) {
      const row=timingIssues[0], n=row.index+1, d=timing(row,lang);
      return say("Note "+n+" was "+d+". Count the preceding beat and play those two attacks together.","第 "+n+" 音"+d+"。数出前一拍，再连着弹这两个音。",n+"번째 음은 "+d+"이에요. 바로 앞 박을 세고 두 음을 이어 연주하세요.");
    }
    if (pitches.length) {
      const row=pitches[0], n=row.index+1, target=GuitarEar.noteName(row.target.midi);
      const heard = pitchLabel(row,lang);
      return say("Note "+n+" · "+heard+". Play "+target+" on its own, then connect it to the phrase.","第 "+n+" 音 · "+heard+"。先单独弹准 "+target+"，再连回乐句。",n+"번째 음 · "+heard+". "+target+" 음을 따로 연주한 뒤 프레이즈에 이어 보세요.");
    }
    if(a.extras)return say("Mute the previous string. There were "+a.extras+" extra attacks.","还有 "+a.extras+" 次额外拨弦。换弦前先止音。","추가 어택이 "+a.extras+"번 들렸어요. 앞줄을 먼저 뮤트하세요.");
    return t("praise",lang);
  }
  function pitchLabel(row,lang=language) {
    if(!row.hit)return t("missed",lang);
    if(row.pitchOK)return t("match",lang);
    if(Math.round(row.hit.pitch)!==row.target.midi)return t("heard",lang)+" "+GuitarEar.noteName(row.hit.pitch);
    const cents=Math.round((row.hit.pitch-row.target.midi)*100);
    return (cents>0?"+":"")+cents+"¢";
  }
  function renderReview(){
    $("returnFile").disabled=!result || result.sample || !$("alias").value.trim();
    $("review").hidden=!result;if(!result)return;
    if ($("sampleNotice")) $("sampleNotice").hidden=!result.sample;
    const a=result.assessment;
    $("pitchScore").textContent=a.pitch+"%";$("rhythmScore").textContent=a.rhythm===null?"—":a.rhythm+"%";
    $("intervalMetric").hidden=pack.teacher.focus!=="ear";$("intervalScore").textContent=a.intervalScore+"%";
    $("goalStatus").textContent=t(result.goalMet?"met":"working")+" · "+t("goal")+" "+result.targetPercent+"%";
    $("hintStatus").hidden=result.usedNoteHint===undefined;$("hintStatus").textContent=t(result.usedNoteHint?"withHint":"byEar");
    $("advice").textContent=adviceFor(a);$("resultStatus").textContent="";
    $("rows").replaceChildren(...a.rows.map(row=>{
      const li=document.createElement("li");li.textContent=[GuitarEar.noteName(row.target.midi),pitchLabel(row),timing(row)].filter(Boolean).join(" · ");
      if(!row.pitchOK || (row.delta!==null && !row.timeOK))li.className="bad";return li;
    }));
  }
  async function share(){
    if(!result)return;
    const a=result.assessment;
    const body=["Fretroom · "+t("review"),result.sample && t("sampleNotice"),pack.title[language]+" · "+lesson().title[language],pack.teacher.name[language]+" · "+result.bpm+" BPM",
      result.when.toLocaleDateString(document.documentElement.lang),t("pitch")+" "+a.pitch+"% · "+t("rhythm")+" "+a.rhythm+"%",pack.teacher.focus==="ear" && t("intervals")+" "+a.intervalScore+"%",
      $("goalStatus").textContent,isEcho() && $("hintStatus").textContent,pack.assignmentNote,adviceFor(a),
      ...Array.from($("rows").children,(v,i)=>(i+1)+". "+v.textContent)].filter(Boolean).join("\n");
    try{
      if(navigator.share){await navigator.share({title:"Fretroom",text:body});$("resultStatus").textContent=t("handedOff");return;}
    }catch(e){if(e.name==="AbortError")return;}
    download(body,"text/plain;charset=utf-8","Fretroom-review.txt");$("resultStatus").textContent=t("downloaded");
  }
  function download(body,type,filename){
    const url=URL.createObjectURL(new Blob([body],{type}));
    const anchor=document.createElement("a");anchor.href=url;anchor.download=filename;anchor.click();
    setTimeout(()=>URL.revokeObjectURL(url),1500);
  }
  $("alias").oninput=()=>{ $("returnFile").disabled=!result || result.sample || !$("alias").value.trim(); };
  $("returnFile").onclick=()=>{
    const learner=$("alias").value.trim();
    if(!learner || learner.length>48 || !result || result.sample)return;
    const a=result.assessment, l=lesson();
    const receipt={version:1,id:result.id,courseID:pack.courseID,lessonID:l.id,title:l.title,learner,
      scoreSignature:l.notes.map(n=>n.midi+"@"+Math.round(n.beat*1000)).join(","),bpm:result.bpm,
      date:result.when.getTime()/1000,pitch:a.pitch,rhythm:a.rhythm,advice:text(adviceFor(a,"en"),adviceFor(a,"zh"),adviceFor(a,"ko")),
      intervalAccuracy:pack.teacher.focus==="ear"?a.intervalScore:undefined, targetPercent:result.targetPercent,
      goalMet:result.goalMet, usedNoteHint:result.usedNoteHint};
    download(JSON.stringify(receipt),"application/json","Fretroom-review.fretreview");$("resultStatus").textContent=t("returned");
  };
  $("lang").onchange=e=>{language=e.target.value;try{localStorage.setItem("fretroom.language",language);}catch{}render();};
  $("lesson").onchange=e=>{stop();lessonIndex=Number(e.target.value);bpm=lesson().bpm;result=null;resetHint();render();};
  $("bpm").oninput=e=>{bpm=Number(e.target.value);$("tempo").value=bpm+" BPM";};
  $("packFile").onchange=async e=>{
    const file=e.target.files[0];e.target.value="";if(!file)return;
    stop();const token=generation;
    try{
      if(file.size>24*1024*1024)throw new Error();
      const next=JSON.parse(await file.text());if(token!==generation)return;
      if(!GuitarEar.validate(next) || (!Object.keys(next.recordings ?? {}).length && file.size>512*1024))throw new Error();
      for(const [id,encoded] of Object.entries(next.recordings ?? {}))await GuitarEar.verifiedRecording(encoded,id);
      if(token!==generation)return;
      pack=next;lessonIndex=0;bpm=lesson().bpm;result=null;resetHint();render();
    }catch{if(token===generation){statusKey="packError";controls();}}
  };
  $("recording").onchange=e=>{const file=e.target.files[0];e.target.value="";analyzeFile(file);};
  if ($("sample")) $("sample").onclick=()=>{
    if (!sampleAudio || mode!=="idle") return;
    stop();pack=defaultPack;lessonIndex=0;bpm=60;result=null;resetHint();render();
    const bytes=Uint8Array.from(atob(sampleAudio),c=>c.charCodeAt(0));
    analyzeFile(new File([bytes],"SampleTake.wav",{type:"audio/wav"}),true);
  };
  $("example").onclick=play;$("original").onclick=playOriginal;$("listen").onclick=listen;$("send").onclick=share;
  $("noteHint").onclick=()=>{revealed=!revealed;if(revealed)usedHint=true;render();};
  $("slow").onclick=()=>{bpm=Math.max(40,Math.round(result.bpm*pack.teacher.retryPercent/100));stop();result=null;resetHint();render();$("bpm").scrollIntoView({block:"center"});};
  window.addEventListener("pagehide",()=>stop());
  document.addEventListener("visibilitychange",()=>{if(document.hidden && ["live","opening","example","original"].includes(mode)){if(mode==="live" && hits.length)finish();else stop();}});
  render();
})();
