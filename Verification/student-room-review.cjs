// Check lesson consent, re-review, persistence and both studio transports.
const assert=require("node:assert/strict"),path=require("node:path"),fs=require("node:fs"),http=require("node:http");
const os=require("node:os");
const {pathToFileURL}=require("node:url"),withChrome=require("./chrome-session.cjs");
const root=path.join(__dirname,".."),html=path.join(root,"GuitarTeacherTwin/StudentRoom.html");
const reply={review_version:4,model:"test-audio-model",status:"reviewed",reference:"romance",tone:"The notes ring evenly.",note_check:"The melody matches.",exercise:"Play the top line alone.",spots:[]};
(async()=>{
 const received=[];let failNext=true;
 const folder=fs.mkdtempSync(path.join(os.tmpdir(),"fretroom-full-take-"));
 const source=fs.readFileSync(path.join(root,"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"));
 const data=source.indexOf("data")+8, pcm=source.subarray(data,data+source.readUInt32LE(data-4));
 const long=Buffer.concat([source.subarray(0,data),pcm,pcm]);
 long.writeUInt32LE(long.length-8,4);long.writeUInt32LE(2*pcm.length,data-4);
 const longFile=path.join(folder,"long.wav");fs.writeFileSync(longFile,long);
 const server=http.createServer((req,res)=>{
  if(req.url==="/studio.html"){res.setHeader("Content-Type","text/html");return fs.createReadStream(html).pipe(res);}
  if(req.url!=="/api/listen"){res.writeHead(404);return res.end();}
  const parts=[];req.on("data",b=>parts.push(b));req.on("end",()=>{
   received.push({headers:req.headers,body:Buffer.concat(parts)});
   res.setHeader("Content-Type","application/json");
   if(failNext){failNext=false;res.writeHead(503);return res.end(JSON.stringify({error:"Studio busy."}));}
   res.end(JSON.stringify({...reply,scope:req.headers["x-fretroom-teachers"].endsWith("-full")?"full":"opening",duration:48}));
  });
 });
 await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
 try{
  for(const apple of [false,true])await withChrome(async({call,js,until,upload,errors})=>{
   if(apple)await call("Page.addScriptToEvaluateOnNewDocument",{source:`window.webkit={messageHandlers:{studentAudio:{postMessage(m){if(m.action==="review"){(window.jobs??=[]).push(m);window.roomAppleReviewResult(m.id,{...${JSON.stringify(reply)},scope:m.teachers.endsWith("-full")?"full":"opening",duration:48},null);}}}}};`});
   await call("Page.navigate",{url:apple?pathToFileURL(html).href:`http://127.0.0.1:${server.address().port}/studio.html`});
   await until('window.FretroomNative && document.getElementById("teacherPortrait").complete');
   await js('lessonNotes.value="confidential musical cue";saveNotes.click()');
   if(apple)await js('studioAddress.value="https://example.com/studio";studioAddress.dispatchEvent(new Event("change"))');
   await upload("#importFile",path.join(root,"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"));
   if(!apple){await until('listeningStatus.textContent==="Studio busy."');assert.equal(received.length,1);await js('requestListening.click()');}
   await until('listeningStatus.textContent.includes("test-audio-model")');
   const m=apple?await js('({headers:jobs[0].teachers,body:jobs[0].audio,count:jobs.length,keys:Object.keys(jobs[0])})'):null;
   const body=apple?Buffer.from(m.body,"base64"):received.at(-1).body;
   assert.equal(body.toString("ascii",0,4),"RIFF");assert(!body.includes("confidential musical cue"));
   assert.equal(apple?m.headers:received.at(-1).headers["x-fretroom-teachers"],"listen-classical-romance");
   const lesson=async()=>JSON.parse(Buffer.from(apple?await js("jobs.at(-1).lesson"):received.at(-1).headers["x-fretroom-lesson"],"base64").toString("utf8"));
   assert.deepEqual(await lesson(),{version:1});
   if(apple){assert.equal(m.count,1);assert(!m.keys.includes("notes"));}else assert.equal(received.length,2);
   await js('lessonNotes.value="Goal: Résolve the chord change at 56 BPM.\\nPrivate scheduling details";lessonGoal.value="barre";shareCue.checked=true;saveNotes.click();requestListening.click()');
   await until('requestListening.hidden && listeningStatus.textContent.includes("test-audio-model")');
   assert.deepEqual(await lesson(),{version:1,goal:"barre",bpm:56,cue:"Résolve the chord change at 56 BPM."});
   await js('shareCue.checked=false;saveNotes.click();requestListening.click()');
   await until('requestListening.hidden && listeningStatus.textContent.includes("test-audio-model")');
   assert.deepEqual(await lesson(),{version:1,goal:"barre",bpm:56});
   await js('FretroomNative.takes()');await call("Page.reload");await until('document.getElementById("listeningStatus")?.textContent.includes("test-audio-model")');
   if(apple)assert.equal(await js('window.jobs?.length||0'),0);else assert.equal(received.length,4);
   const count=()=>apple?js("window.jobs?.length||0"):received.length;
   const request=async()=>apple?await js('({mode:jobs.at(-1).teachers,bytes:atob(jobs.at(-1).audio).length})'):
       {mode:received.at(-1).headers["x-fretroom-teachers"],bytes:received.at(-1).body.length};
   const before=await count();
   await upload("#importFile",longFile);
   await until('!requestFullListening.hidden && !requestFullListening.disabled && reviewScope.textContent.startsWith("First 30")');
   const opening=await request();
   assert.equal(opening.mode,"listen-classical-romance");assert.equal(await count(),before+1);
   await js('requestFullListening.click()');
   await until('reviewScope.textContent.startsWith("Full take") && requestFullListening.hidden');
   const full=await request();assert.equal(full.mode,"listen-classical-romance-full");
   assert(full.bytes>opening.bytes*1.5);assert.equal(await count(),before+2);
   assert.deepEqual(errors,[]);
  });
  console.log("Automatic HTTP and iOS-bridge reviews, retry, local notes and duplicate prevention passed.");
 }finally{server.close();fs.rmSync(folder,{recursive:true});}
})().catch(e=>{console.error(e);process.exitCode=1;});
