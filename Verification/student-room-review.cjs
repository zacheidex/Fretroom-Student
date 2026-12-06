// Exercise both optional studio transports without transmitting lesson notes.
const assert=require("node:assert/strict"),path=require("node:path"),fs=require("node:fs"),http=require("node:http");
const {pathToFileURL}=require("node:url"),withChrome=require("./chrome-session.cjs");
const root=path.join(__dirname,".."),html=path.join(root,"GuitarTeacherTwin/StudentRoom.html");
const reply={melody:{status:"recognized",matched_notes:10,reference_notes:12},moments:[],timing:{}};
(async()=>{
 let received=null;
 const server=http.createServer((req,res)=>{
  if(req.url==="/studio.html"){res.setHeader("Content-Type","text/html");return fs.createReadStream(html).pipe(res);}
  if(req.url!=="/api/analyze"){res.writeHead(404);return res.end();}
  const parts=[];req.on("data",b=>parts.push(b));req.on("end",()=>{received={headers:req.headers,body:Buffer.concat(parts)};res.setHeader("Content-Type","application/json");res.end(JSON.stringify(reply));});
 });
 await new Promise(resolve=>server.listen(0,"127.0.0.1",resolve));
 try{
  for(const apple of [false,true])await withChrome(async({call,js,until,upload,errors})=>{
   if(apple)await call("Page.addScriptToEvaluateOnNewDocument",{source:`window.webkit={messageHandlers:{studentAudio:{postMessage(m){if(m.action==="review"){window.sentReview=m;window.roomAppleReviewResult(m.id,${JSON.stringify(reply)},null);}}}}};`});
   await call("Page.navigate",{url:apple?pathToFileURL(html).href:`http://127.0.0.1:${server.address().port}/studio.html`});
   await until('window.FretroomNative && document.getElementById("teacherPortrait").complete');
   await js('document.getElementById("lessonNotes").value="confidential musical cue";document.getElementById("saveNotes").click()');
   if(apple)await js('document.getElementById("studioAddress").value="https://example.com/my-studio/"');
   await upload("#importFile",path.join(root,"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"));
   await until('document.getElementById("takes").value.startsWith("import-") && !document.getElementById("feedback").hidden');
   assert(!received);assert(!await js('window.sentReview'));assert(!await js('document.getElementById("compareMelody").hidden'));
   await js('document.getElementById("compareMelody").click()');
   await until('document.getElementById("categories").innerText.includes("10 of 12")');
   if(apple){
    assert.equal(await js('sentReview.teachers'),"jun");assert.equal(await js('atob(sentReview.audio).slice(0,4)'),"RIFF");
    assert(!await js('JSON.stringify(sentReview).includes("confidential musical cue")'));
   }else{
    assert.equal(received.headers["x-fretroom-teachers"],"jun");assert.equal(received.body.subarray(0,4).toString(),"RIFF");
    assert(!received.body.includes("confidential musical cue"));received=null;
   }
   await call("Page.reload");await until('document.getElementById("takes")?.value.startsWith("import-") && document.getElementById("categories").innerText.includes("10 of 12")');
   assert.deepEqual(errors,[]);
  });
  console.log("Optional studio HTTP and simulated iOS bridge passed. Automatic review stayed local and neither request contained notes.");
 }finally{server.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
