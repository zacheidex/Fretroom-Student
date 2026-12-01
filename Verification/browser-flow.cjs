// Exercises the native-exported, standalone classroom in a clean Chromium profile.
const assert = require("node:assert/strict");
const {spawn} = require("node:child_process");
const fs = require("node:fs");
const http = require("node:http");
const os = require("node:os");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const root=path.join(__dirname,"..");
const examples=path.join(root,"Build/Fretroom-1.2");
const [html=path.join(examples,"Fretroom-Classroom.html"), pack=path.join(examples,"In-the-pocket.fretroom"),
  echoPack=path.join(examples,"Sora-listening-room.fretroom")]=process.argv.slice(2);
const wave=path.join(root,"GuitarTeacherTwin/AudioResources/SampleTake.wav");
const chrome=process.env.CHROME_BIN || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));

(async()=>{
  const pageData=fs.readFileSync(html);
  const folder=fs.mkdtempSync(path.join(os.tmpdir(),"Fretroom-browser-"));
  const server=http.createServer((request,response)=>{
    if(request.url==="/signal.wav"){response.writeHead(200,{"Content-Type":"audio/wav"}).end(fs.readFileSync(wave));return;}
    if(request.url!=="/"){response.writeHead(404).end();return;}
    response.writeHead(200,{"Content-Type":"text/html; charset=utf-8"});response.end(pageData);
  });
  await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
  const chromeProcess=spawn(chrome,["--headless=new","--no-first-run","--disable-background-networking","--disable-extensions",
    "--autoplay-policy=no-user-gesture-required","--remote-debugging-pipe","--user-data-dir="+folder,"about:blank"],{stdio:["ignore","ignore","ignore","pipe","pipe"]});
  let count=0, leftover=Buffer.alloc(0), session;
  const pending=new Map(), errors=[];
  chromeProcess.stdio[4].on("data",chunk=>{
    leftover=Buffer.concat([leftover,chunk]);
    for(let i;(i=leftover.indexOf(0))!==-1;){
      const msg=JSON.parse(leftover.toString("utf8",0,i));leftover=leftover.subarray(i+1);
      if (msg.method==="Runtime.exceptionThrown")errors.push(msg.params.exceptionDetails.text);
      const job=pending.get(msg.id);
      if(job){pending.delete(msg.id);clearTimeout(job.timer);msg.error?job.reject(new Error(msg.error.message)):job.resolve(msg.result);}
    }
  });
  function call(method,params={},inTab=true){
    const id=++count;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>{pending.delete(id);reject(new Error("Timed out "+method));},12000);
      pending.set(id,{resolve,reject,timer});
      chromeProcess.stdio[3].write(JSON.stringify({id,method,params,sessionId:inTab?session:undefined})+"\0");
    });
  }
  async function js(expression){
    const r=await call("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true,userGesture:true});
    if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);
    return r.result.value;
  }
  async function until(expression, time=10000){
    for(let start=Date.now();Date.now()-start<time;){if(await js(expression))return;await sleep(120);}
    throw new Error("Condition failed: "+expression+" — "+await js("document.getElementById('status')?.textContent+' '+JSON.stringify(window.captureEvents || [])"));
  }
  async function upload(selector,file){
    const {root}=await call("DOM.getDocument");
    const {nodeId}=await call("DOM.querySelector",{nodeId:root.nodeId,selector});
    await call("DOM.setFileInputFiles",{nodeId,files:[path.resolve(file)]});
  }
  try{
    const {targetId}=await call("Target.createTarget",{url:"about:blank"},false);
    session=(await call("Target.attachToTarget",{targetId,flatten:true},false)).sessionId;
    await call("Runtime.enable");await call("Page.enable");
    await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,mobile:true,deviceScaleFactor:2});
    await call("Page.navigate",{url:pathToFileURL(path.resolve(html)).href});
    await until("document.querySelector('#teacherName')?.textContent==='Jun Park'");
    assert.equal(await js("document.documentElement.scrollWidth<=innerWidth"),true);
    assert.equal(await js("document.querySelector('#lesson').options.length"),3);
    if(process.env.FRETROOM_SCREENSHOT){
      const png=await call("Page.captureScreenshot",{format:"png"});
      fs.writeFileSync(process.env.FRETROOM_SCREENSHOT,Buffer.from(png.data,"base64"));
    }
    await upload("#recording",wave);
    await until("document.querySelector('#pitchScore').textContent==='83%'");
    assert.equal(await js("document.querySelector('#rhythmScore').textContent"),"80%");
    assert.match(await js("document.querySelector('#advice').textContent"),/D♯3/);
    await call("Browser.setDownloadBehavior",{behavior:"allow",downloadPath:folder},false);
    await js("document.querySelector('#alias').value='Test learner';document.querySelector('#alias').dispatchEvent(new Event('input'));document.querySelector('#returnFile').click()");
    const downloaded=path.join(folder,"Fretroom-review.fretreview");
    for(let i=0;i<40&&!fs.existsSync(downloaded);i++)await sleep(100);
    const receipt=JSON.parse(fs.readFileSync(downloaded,"utf8"));
    assert.equal(receipt.courseID,"first-steps");assert.equal(receipt.pitch,83);assert.equal(receipt.rhythm,80);
    assert.equal(receipt.scoreSignature,"40@0,45@1000,50@2000,55@3000,59@4000,64@5000");
    assert.match(receipt.advice.ko,/D♯3/);
    if(process.env.FRETROOM_RETURN_PATH)fs.copyFileSync(downloaded,process.env.FRETROOM_RETURN_PATH);
    for(const [lang,title] of [["zh","练习室"],["ko","연습실"],["en","Practice room"]]){
      await js("document.querySelector('#lang').value="+JSON.stringify(lang)+";document.querySelector('#lang').dispatchEvent(new Event('change'));");
      assert.equal(await js("document.querySelector('h1').textContent"),title);
    }
    await js("document.querySelector('#slow').click()");
    assert.equal(await js("document.querySelector('#bpm').value"),"51");
    await js("document.querySelector('#example').click()");
    await until("document.querySelector('#example').textContent==='Stop example'");
    await js("document.querySelector('#example').click()");
    await upload("#packFile",pack);
    await until("document.querySelector('#teacherName').textContent==='Maya Reyes'");
    assert.equal(await js("document.querySelector('#courseName').textContent"),"In the pocket");
    console.log("Standalone file, mobile layout, native course import, three languages, audio upload, slow retry and playback passed.");
    await upload("#packFile",echoPack);
    await until("document.querySelector('#teacherName').textContent==='Sora Han'");
    assert.equal(await js("document.querySelector('#notes').hidden"),true);
    assert.match(await js("document.querySelector('#target').textContent"),/90%/);
    // Observe the actual decoded buffer reaching the browser's playback node.
    await js("window.attachmentDuration=0;const start=AudioBufferSourceNode.prototype.start;AudioBufferSourceNode.prototype.start=function(...args){window.attachmentDuration=this.buffer?.duration || 0;return start.apply(this,args)}");
    await js("document.querySelector('#original').click()");
    await until("window.attachmentDuration>5 && window.attachmentDuration<7");
    await js("document.querySelector('#original').click();document.querySelector('#noteHint').click()");
    assert.equal(await js("document.querySelector('#notes').hidden"),false);
    await js("document.querySelector('#noteHint').click()");
    await upload("#recording",wave);
    await until("document.querySelector('#intervalScore').textContent==='60%' && !document.querySelector('#review').hidden");
    assert.match(await js("document.querySelector('#advice').textContent"),/up 5 semitones.*up 6 semitones/);
    assert.match(await js("document.querySelector('#goalStatus').textContent"),/Keep practicing/);
    assert.equal(await js("document.querySelector('#hintStatus').textContent"),"Note hint used");
    const echoFolder=path.join(folder,"echo");
    fs.mkdirSync(echoFolder);
    await call("Browser.setDownloadBehavior",{behavior:"allow",downloadPath:echoFolder},false);
    await js("document.querySelector('#returnFile').click()");
    const echoFile=path.join(echoFolder,"Fretroom-review.fretreview");
    for(let i=0;i<50&&!fs.existsSync(echoFile);i++)await sleep(100);
    const returned=JSON.parse(fs.readFileSync(echoFile,"utf8"));
    assert.equal(returned.courseID,"sora-open-call");assert.equal(returned.lessonID,"open-call");
    assert.equal(returned.intervalAccuracy,60);assert.equal(returned.goalMet,false);assert.equal(returned.targetPercent,90);
    assert.equal(returned.usedNoteHint,true);assert.match(returned.advice.ko,/반음 6개/);
    if(process.env.FRETROOM_ECHO_RETURN_PATH)fs.copyFileSync(echoFile,process.env.FRETROOM_ECHO_RETURN_PATH);
    await js("document.querySelector('#slow').click()");
    assert.equal(await js("document.querySelector('#bpm').value"),"48");
    assert.equal(await js("document.querySelector('#notes').hidden"),true);
    console.log("Teacher's embedded AAC, echo hints, interval coaching, course target and the returned student file passed.");
    // Feed a real browser MediaStream from a known waveform. Physical microphone permissions are device-specific.
    const origin="http://127.0.0.1:"+server.address().port;
    await call("Page.bringToFront");
    await call("Page.addScriptToEvaluateOnNewDocument",{source:`
      window.captureEvents=[];
      navigator.mediaDevices.getUserMedia=async()=>{
        const ctx=new AudioContext({sinkId:{type:"none"}});
        window.fixtureContext=ctx;
        const destination=ctx.createMediaStreamDestination();
        const source=ctx.createBufferSource();
        source.buffer=await ctx.decodeAudioData(await (await fetch("/signal.wav")).arrayBuffer());
        source.connect(destination);await ctx.resume();
        source.start(ctx.currentTime+0.9);return destination.stream;
      };`});
    await call("Page.navigate",{url:origin+"/"});
    await until("document.querySelector('#teacherName')?.textContent==='Jun Park'");
    await js("document.querySelector('#listen').click()");
    await until("document.querySelector('#listen').textContent==='Finish take'",22000);
    await until("!document.querySelector('#review').hidden",18000);
    const pitch=await js("document.querySelector('#pitchScore').textContent");
    assert.equal(pitch,"83%");
    assert.match(await js("document.querySelector('#rows').textContent"),/D♯3/);
    assert.deepEqual(errors,[]);
    console.log("Live MediaStream, AudioWorklet, note detection, automatic finish and correction passed. Pitch: "+pitch);
  } finally {
    try{await call("Browser.close",{},false);}catch{}
    chromeProcess.kill();server.close();
    await sleep(200);fs.rmSync(folder,{recursive:true,force:true,maxRetries:3});
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
