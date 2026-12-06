// Live review of the same recording with two lessons from the same local teacher.
const assert=require("node:assert/strict");
const withChrome=require("./chrome-session.cjs");
const [url,wav]=process.argv.slice(2);
if(!url||!wav)throw Error("Supply the studio URL and the changed-note Spanish Romance recording.");
withChrome(async({call,js,until,upload,errors})=>{
  await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,deviceScaleFactor:1,mobile:true});
  await call("Page.navigate",{url});await until("!!window.FretroomNative");
  await js('contextEditor.open=true;lessonNotes.value="Goal: begin with two strings. 54 BPM";lessonGoal.value="barre";shareCue.checked=true;saveNotes.click()');
  await upload("#importFile",wav);
  await until('!twinPlan.hidden && planTitle.textContent==="Two-string barre"');
  assert.match(await js('planPlay.textContent'),/54 BPM/);
  assert.match(await js('listeningDetails.innerText'),/Measure 2, beat 3/);
  await js('markPlan.click();lessonGoal.value="";lessonNotes.value="Focus: PIMA at 60 BPM";saveNotes.click();requestListening.click()');
  await until('planTitle.textContent.includes("arpeggios") && requestListening.hidden');
  assert.match(await js('listeningDetails.innerText'),/G♯4.*G4/);
  await js('launchPlan.click()');assert.deepEqual(await js('[pattern.value,tempo.value]'),["pima","60"]);
  await js('document.querySelector("[data-tab=record]").click();document.querySelector("[data-style=metal]").click()');
  assert.equal(await js('lastLesson.hidden && lessonNotes.value===""'),true);
  await js('document.querySelector("[data-style=classical]").click()');
  await call("Page.reload");await until('document.getElementById("planTitle")?.textContent.includes("arpeggios")');
  assert.match(await js('lastLesson.textContent'),/Two-string barre/);
  assert.deepEqual(errors,[]);
  console.log("Same take, two lesson plans, pitch evidence, drill tempo, teacher isolation and saved practice history passed.");
}).catch(error=>{console.error(error.message);process.exitCode=1;});
