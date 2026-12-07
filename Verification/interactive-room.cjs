// Drive every classical assignment, then feed real PCM through the browser microphone path.
const assert=require("node:assert/strict"),path=require("node:path");
const {pathToFileURL}=require("node:url"),withChrome=require("./chrome-session.cjs");
withChrome(async({call,js,until,errors})=>{
 await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,deviceScaleFactor:1,mobile:true});
 const room=pathToFileURL(path.resolve(__dirname,"../GuitarTeacherTwin/StudentRoom.html")).href;
 await call("Page.navigate",{url:room});await until("!!window.FretroomNative");
 await js('localStorage.setItem("fretroom.studio.style","metal");localStorage.setItem("fretroom.live.pattern","alternate")');
 await call("Page.reload");await until('document.getElementById("teacherName")?.textContent==="Jun Park"');
 await js('tryExample.click();contextEditor.open=true');
 for(const id of await js('Object.keys(TeacherExercises)')){
  await js('lessonGoal.value='+JSON.stringify(id)+';saveNotes.click();launchPlan.click()');
  assert.equal(await js('pattern.value'),id);
  assert.equal(await js('practiceTab.hidden || start.disabled || fingers.children.length<2'),false);
  await js('document.querySelector("[data-tab=record]").click()');
 }
 // Replace only the physical input. The normal detector, pitch tracker and guide still run.
 await js(`(async()=>{window.sourceContext=new AudioContext();await sourceContext.resume();
 const dest=sourceContext.createMediaStreamDestination();
 navigator.mediaDevices.getUserMedia=async()=>dest.stream;
 window.pluck=hz=>{const a=sourceContext,o=a.createOscillator(),g=a.createGain(),t=a.currentTime+.02;
 o.type="triangle";o.frequency.value=hz;g.gain.setValueAtTime(.00001,t);g.gain.exponentialRampToValueAtTime(.34,t+.007);g.gain.exponentialRampToValueAtTime(.0001,t+.5);
 o.connect(g);g.connect(dest);o.start(t);o.stop(t+.51);};})()`);
 await js('lessonGoal.value="transition";saveNotes.click();launchPlan.click();start.click()');
 await until('guidance.textContent==="Listening…" || guidance.textContent==="Play the pattern"',7000);
 await js('pluck(293.665)');await until('pitchCheck.textContent.includes("Heard D4")',3000);
 assert.match(await js('liveStep.textContent'),/A4/);
 await js('pluck(440)');await until('pitchCheck.textContent==="Matched A4"',3000);
 assert.match(await js('liveStep.textContent'),/G4/);
 await js('pluck(392)');await until('pitchCheck.textContent==="Matched G4"',3000);
 assert.match(await js('liveStep.textContent'),/Round 2/);
 await js('document.getElementById("stop").click()');await until('mode.textContent==="Practice finished"');
 assert.match(await js('liveStep.textContent'),/1 complete round/);assert.deepEqual(errors,[]);
 console.log("All nine assignments launch. PCM D4 holds the A4 target, A4 and G4 advance it, and one completed round is remembered on finish.");
}).catch(e=>{console.error(e);process.exitCode=1;});
