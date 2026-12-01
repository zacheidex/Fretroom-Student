/* Capture the running room. Frame timing comes from the example player's clock. */
const fs=require("node:fs"),path=require("node:path"),{pathToFileURL}=require("node:url");
const chrome=require("../Verification/chrome-session.cjs");
const root=path.join(__dirname,".."),frames=path.join(root,"Build/Presentation/frames");
fs.mkdirSync(frames,{recursive:true});
chrome(async({call,js,until,sleep})=>{
 await call("Emulation.setDeviceMetricsOverride",{width:1366,height:850,deviceScaleFactor:1,mobile:false});
 await call("Page.addScriptToEvaluateOnNewDocument",{source:'const AudioElement=window.Audio;window.Audio=class extends AudioElement{constructor(...args){super(...args);window.demoPlayback=this;}};'});
 await call("Page.navigate",{url:pathToFileURL(path.join(root,"GuitarTeacherTwin/StudentRoom.html")).href});
 await until('document.querySelectorAll("#teacherCards img").length===4 && [...document.querySelectorAll("#teacherCards img")].every(i=>i.complete&&i.naturalWidth)');
 await js('document.getElementById("play").click()');
 await until('window.demoPlayback?.currentTime>0');
 const read=()=>js('window.demoPlayback.ended?24:window.demoPlayback.currentTime');
 let phase=0,prev=-1;const times=[];
 for(let i=0;;i++){
  const t=await read();if(t>=23.95 || t<prev)break;
  if(t>=7&&phase===0){await js('document.querySelector("[data-jump=categoriesTitle]").click()');phase++;}
  if(t>=15&&phase===1){await js('document.querySelector("[data-jump=planTitle]").click()');phase++;}
  const buffer=await call("Page.captureScreenshot",{format:"jpeg",quality:88});
  const name="frame-"+String(i).padStart(4,"0")+".jpg";fs.writeFileSync(path.join(frames,name),Buffer.from(buffer.data,"base64"));
  times.push({name,t});prev=t;await sleep(150);
 }
 if(times.length<45 || prev<23)throw Error("Incomplete recording "+prev);
 times[0].t=0;const list=times.map(({name,t},i)=>"file '"+name+"'\nduration "+((times[i+1]?.t??24)-t).toFixed(5)).join("\n");
 fs.writeFileSync(path.join(frames,"frames.txt"),list+"\nfile '"+times.at(-1).name+"'\n");
 console.log("Captured "+times.length+" frames of the 24-second performance.");
}).catch(e=>{console.error(e);process.exitCode=1;});
