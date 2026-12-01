const assert=require("node:assert/strict"),{pathToFileURL}=require("node:url"),path=require("node:path");
const withChrome=require("./chrome-session.cjs"), fs=require("node:fs");
const root=path.join(__dirname,"..");
const clip=Buffer.alloc(44+32000*2);
clip.write('RIFF');clip.writeUInt32LE(clip.length-8,4);clip.write('WAVEfmt ',8);clip.writeUInt32LE(16,16);
clip.writeUInt16LE(1,20);clip.writeUInt16LE(1,22);clip.writeUInt32LE(16000,24);clip.writeUInt32LE(32000,28);
clip.writeUInt16LE(2,32);clip.writeUInt16LE(16,34);clip.write('data',36);clip.writeUInt32LE(clip.length-44,40);
(async()=>{
 for(const apple of [false,true])await withChrome(async({call,js,until,errors})=>{
  const local=pathToFileURL(path.join(root,"GuitarTeacherTwin/StudentRoom.html")).href;
  if(apple)await call("Page.addScriptToEvaluateOnNewDocument",{source:`window.webkit={messageHandlers:{studentAudio:{postMessage(m){
  if(m.action==="review"){window.sentReview=m; const demo=window.roomLocalReview({duration:2,hits:[],rms:0},m.teachers.split(","));window.roomAppleReviewResult(m.id,demo,null);}
  }}}};`});
  const server=new URL("studio.html",JSON.parse(fs.readFileSync(path.join(root,"Build/private-preview.json"))).url);
  await call("Page.navigate",{url:apple?local:server.href});await until('document.querySelectorAll("#teacherCards article").length===4');
  if(apple)await js('document.getElementById("studioAddress").value="http://192.168.1.15:8766/studio"');
  // Import with a user gesture and request feedback through each actual UI branch.
  await js(`window.roomImport(new File([Uint8Array.from(atob("${clip.toString("base64")}"), c=>c.charCodeAt(0))],"silent.wav",{type:"audio/wav"}))`);
  await until('document.getElementById("takes").value.startsWith("import-")');
  await js('document.getElementById("analyze").click()');
  await until('document.getElementById("analyze").textContent==="View teacher feedback"');
  assert(await js('document.getElementById("sharedObservation").textContent.toLowerCase().includes("quiet")'));
  if(apple)assert(await js('sentReview.teachers.split(",").length===4 && atob(sentReview.audio).slice(0,4)==="RIFF"'));
  assert.deepEqual(errors,[]);console.log(apple?"Passed Apple message contract (simulated native transport).":"Passed connected studio with private server and quiet WAV.");
 });
})().catch(e=>{console.error(e.message.replace(/\/[A-Za-z0-9_-]{24}\//g,"/[private]/"));process.exitCode=1;});
