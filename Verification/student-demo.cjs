const assert = require("node:assert/strict");
const {spawn} = require("node:child_process");
const fs = require("node:fs");
const http = require("node:http");
const os = require("node:os");
const path = require("node:path");
const {pathToFileURL} = require("node:url");
const root = path.resolve(__dirname,"..");
const output = path.join(root,"Build/AndroidStudentDemo");
const sleep = ms => new Promise(resolve=>setTimeout(resolve,ms));

(async()=>{
  const folder=fs.mkdtempSync(path.join(os.tmpdir(),"fretroom-student-check-"));
  const types={"index.html":"text/html; charset=utf-8","manifest.webmanifest":"application/manifest+json","sw.js":"text/javascript","icon-512.png":"image/png"};
  const server=http.createServer((request,response)=>{
    const file=request.url==="/"?"index.html":request.url.slice(1);
    if(!Object.hasOwn(types,file)){response.writeHead(404).end();return;}
    response.writeHead(200,{"Content-Type":types[file]});response.end(fs.readFileSync(path.join(output,file)));
  });
  await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
  const chrome=spawn(process.env.CHROME_BIN||"google-chrome",["--headless=new","--no-first-run","--disable-background-networking","--disable-extensions",
    "--remote-debugging-pipe","--user-data-dir="+folder,"about:blank"],{stdio:["ignore","ignore","ignore","pipe","pipe"]});
  let count=0,buffer=Buffer.alloc(0),session;
  const pending=new Map(),errors=[];
  chrome.stdio[4].on("data",chunk=>{
    buffer=Buffer.concat([buffer,chunk]);
    for(let i;(i=buffer.indexOf(0))!==-1;){
      const msg=JSON.parse(buffer.toString("utf8",0,i));buffer=buffer.subarray(i+1);
      if(msg.method==="Runtime.exceptionThrown")errors.push(msg.params.exceptionDetails.text);
      const job=pending.get(msg.id);
      if(job){pending.delete(msg.id);clearTimeout(job.timer);msg.error?job.reject(new Error(msg.error.message)):job.resolve(msg.result);}
    }
  });
  function call(method,params={},inTab=true){
    const id=++count;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>{pending.delete(id);reject(new Error("Timed out: "+method));},12000);
      pending.set(id,{resolve,reject,timer});chrome.stdio[3].write(JSON.stringify({id,method,params,sessionId:inTab?session:undefined})+"\0");
    });
  }
  async function js(expression){
    const r=await call("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true,userGesture:true});
    if(r.exceptionDetails)throw new Error(r.exceptionDetails.exception?.description||r.exceptionDetails.text);
    return r.result.value;
  }
  async function until(expression){
    for(let i=0;i<100;i++){if(await js(expression))return;await sleep(100);}
    throw new Error("Condition failed: "+expression);
  }
  async function upload(selector,file){
    const {root}=await call("DOM.getDocument");
    const {nodeId}=await call("DOM.querySelector",{nodeId:root.nodeId,selector});
    await call("DOM.setFileInputFiles",{nodeId,files:[file]});
  }
  const q=id=>`document.getElementById(${JSON.stringify(id)})`;
  async function sample(){
    await js(`${q("sample")}.click()`);
    await until(`${q("pitchScore")}.textContent==='83%' && !${q("review")}.hidden`);
    assert.equal(await js(`${q("rhythmScore")}.textContent`),"80%");
    assert.match(await js(`${q("advice")}.textContent`),/D♯3/);
    assert.match(await js(`${q("rows")}.textContent`),/26\d ms late/);
    assert.equal(await js(`${q("sampleNotice")}.hidden`),false);
  }
  try{
    const {targetId}=await call("Target.createTarget",{url:"about:blank"},false);
    session=(await call("Target.attachToTarget",{targetId,flatten:true},false)).sessionId;
    await call("Runtime.enable");await call("Page.enable");
    await call("Emulation.setDeviceMetricsOverride",{width:360,height:800,mobile:true,deviceScaleFactor:1});
    await call("Page.navigate",{url:process.env.FRETROOM_PREVIEW_URL || pathToFileURL(path.join(output,"index.html")).href});
    await until(`${q("teacherName")}?.textContent==='Jun Park'`);
    for(const width of [320,360,412]){
      await call("Emulation.setDeviceMetricsOverride",{width,height:800,mobile:true,deviceScaleFactor:1});
      assert.equal(await js("document.documentElement.scrollWidth<=innerWidth"),true,`Overflow at ${width}px`);
    }
    await sample();
    await js(`${q("alias")}.value='Demo learner';${q("alias")}.dispatchEvent(new Event('input'))`);
    assert.equal(await js(`${q("returnFile")}.disabled`),true,"Sample cannot become a student submission");
    await js(`${q("slow")}.click()`);
    assert.equal(await js(`${q("bpm")}.value`),"51");
    await sample();
    assert.equal(await js(`${q("bpm")}.value`),"60","Sample resets the original tempo");
    const text=value=>({en:value,zh:value,ko:value});
    const pack={version:1,courseID:"rhythm-import",title:text("Imported rhythm course"),teacher:{id:"maya",name:text("Maya Reyes"),cue:text("Listen for the beat"),focus:"rhythm",retryPercent:75},
      lessons:[{id:"other",title:text("Different notes"),instruction:text("Play slowly"),bpm:90,notes:[{midi:60,beat:0},{midi:62,beat:1}]}]};
    const packFile=path.join(folder,"test.fretroom");fs.writeFileSync(packFile,JSON.stringify(pack));
    await upload("#packFile",packFile);await until(`${q("teacherName")}?.textContent==='Maya Reyes'`);
    await sample();assert.equal(await js(`${q("teacherName")}?.textContent`),"Jun Park","Sample resets imported course");
    await upload("#recording",path.join(root,"GuitarTeacherTwin/AudioResources/SampleTake.wav"));
    await until(`!${q("review")}.hidden && ${q("sampleNotice")}.hidden`);
    assert.equal(await js(`${q("pitchScore")}.textContent`),"83%");
    assert.equal(await js(`${q("returnFile")}.disabled`),false);
    await call("Browser.setDownloadBehavior",{behavior:"allow",downloadPath:folder},false);
    await js(`${q("returnFile")}.click()`);
    const receipt=path.join(folder,"Fretroom-review.fretreview");
    for(let i=0;i<40&&!fs.existsSync(receipt);i++)await sleep(100);
    const saved=JSON.parse(fs.readFileSync(receipt));assert.equal(saved.pitch,83);assert.equal(saved.rhythm,80);
    for(const [language,title] of [["zh","练习室"],["ko","연습실"],["en","Practice room"]]){
      await js(`${q("lang")}.value=${JSON.stringify(language)};${q("lang")}.dispatchEvent(new Event('change'))`);
      assert.equal(await js("document.querySelector('h1').textContent"),title);
    }
    await sample();
    if(process.env.FRETROOM_SCREENSHOT){
      await js("scrollTo(0,0)");
      const png=await call("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});
      fs.writeFileSync(process.env.FRETROOM_SCREENSHOT,Buffer.from(png.data,"base64"));
    }
    const origin="http://127.0.0.1:"+server.address().port;
    await call("Page.navigate",{url:origin+"/"});
    await until(`${q("teacherName")}?.textContent==='Jun Park'`);
    await js("navigator.serviceWorker.ready.then(()=>true)");
    const manifest=await call("Page.getAppManifest");assert.deepEqual(manifest.errors,[]);
    const install=await call("Page.getInstallabilityErrors");assert.deepEqual(install.installabilityErrors,[]);
    await call("Network.enable");
    await call("Network.emulateNetworkConditions",{offline:true,latency:0,downloadThroughput:0,uploadThroughput:0});
    await call("Page.navigate",{url:origin+"/"});
    await until(`${q("teacherName")}?.textContent==='Jun Park'`);await sample();
    assert.deepEqual(errors,[]);
    console.log("PASS: phone widths 320/360/412; standalone audio demo 83%/80%; tempo/course reset; sample labeling; audio upload and return file; three languages; installability; offline cached demo.");
  } finally {
    try{await call("Browser.close",{},false);}catch{}
    chrome.kill();server.close();await sleep(250);fs.rmSync(folder,{recursive:true,force:true,maxRetries:3});
  }
})().catch(error=>{console.error(error);process.exitCode=1;});
