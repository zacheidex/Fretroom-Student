const assert=require("node:assert/strict");
const fs=require("node:fs");
const path=require("node:path");
const withChrome=require("./chrome-session.cjs");
const root=path.resolve(__dirname,"..");
const preview=JSON.parse(fs.readFileSync(path.join(root,"Build/private-preview.json"))).url;
const q=id=>`document.getElementById(${JSON.stringify(id)})`;

withChrome(async({call,js,until,upload,errors,directory,sleep})=>{
  await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,mobile:true,deviceScaleFactor:1});
  await call("Emulation.setTouchEmulationEnabled",{enabled:true});
  await call("Page.navigate",{url:preview+"classical.html"});
  await until(`${q("status")}?.textContent==='Choose your take or try an example.'`);
  for(const width of [320,360,390,412,768]){
    await call("Emulation.setDeviceMetricsOverride",{width,height:844,mobile:true,deviceScaleFactor:1});
    assert.equal(await js("document.documentElement.scrollWidth<=innerWidth"),true,`Landing overflow at ${width}px`);
  }
  await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,mobile:true,deviceScaleFactor:1});
  async function screenshot(name){
    await js("scrollTo(0,0)");
    const shot=await call("Page.captureScreenshot",{format:"png",captureBeyondViewport:true});
    fs.writeFileSync(path.join(root,"Build/Validation",name),Buffer.from(shot.data,"base64"));
  }
  await screenshot("classical-phone-start.png");
  await js(`window.lastAnalysis=null;const nativeFetch=window.fetch.bind(window);window.fetch=async(...args)=>{const response=await nativeFetch(...args);if(String(args[0]).endsWith('/api/analyze')&&response.ok)window.lastAnalysis=await response.clone().json();return response;}`);
  assert.equal(await js(`${q("record")}.hidden`),true,"LAN HTTP should offer file upload instead of a broken microphone button");
  await js(`${q("referenceDemo")}.click()`);
  await until(`!${q("feedback")}.hidden && !${q("analyze")}.disabled`);
  assert.equal(await js(`${q("melodyValue")}.textContent`),"Recognized");
  assert.match(await js(`${q("melodyDetail")}.textContent`),/\+2 semitones/);
  assert.equal(await js("window.lastAnalysis.melody.check_spots.length"),0);
  assert.equal(await js(`${q("coachSource")}.textContent`),"AI practice plan");
  for(const width of [320,360,390,412]){
    await call("Emulation.setDeviceMetricsOverride",{width,height:844,mobile:true,deviceScaleFactor:1});
    assert.equal(await js("document.documentElement.scrollWidth<=innerWidth"),true,`Feedback overflow at ${width}px`);
    assert.equal(await js("[...document.querySelectorAll('.metric strong')].every(node=>node.scrollWidth<=node.clientWidth)"),true,`Metric text overflow at ${width}px`);
  }
  await call("Emulation.setDeviceMetricsOverride",{width:390,height:844,mobile:true,deviceScaleFactor:1});
  await screenshot("classical-phone-feedback.png");
  await js(`${q("pauseDemo")}.click()`);
  await until(`!${q("feedback")}.hidden && !${q("analyze")}.disabled`);
  const pause=await js("window.lastAnalysis.moments.find(moment=>moment.time>7 && moment.time<8.5)");
  assert.ok(pause && pause.gap_ms>650,"Inserted pause should create a marker near eight seconds");
  await js(`${q("speed")}.value='0.75';${q("speed")}.dispatchEvent(new Event('change'));document.querySelector('#moments .moment button').click()`);
  await until(`!${q("playback")}.paused`);
  assert.equal(await js(`${q("playback")}.playbackRate`),.75);
  assert.equal(await js(`${q("reviewSpeed")}.value`),"0.75");
  await js("document.querySelectorAll('#moments .moment button')[1].click()");
  assert.equal(await js(`${q("stopLoop")}.hidden`),false);
  await js(`${q("stopLoop")}.click()`);
  assert.equal(await js(`${q("stopLoop")}.hidden`),true);
  await js(`${q("playback")}.pause()`);
  await screenshot("classical-phone-pause.png");
  await upload("#takeFile",path.join(root,"Build/Validation/romance-wrong-note.wav"));
  await js(`${q("analyze")}.click()`);
  await until(`!${q("feedback")}.hidden && !${q("analyze")}.disabled`);
  const changes=await js("window.lastAnalysis.melody.check_spots");
  assert.equal(changes.length,1);assert.equal(changes[0].expected,"G4");assert.equal(changes[0].detected,"G♯4");
  assert.ok(Math.abs(changes[0].time-3.87)<.15);
  assert.equal(await js(`${q("sampleTag")}.hidden`),true);
  assert.match(await js(`${q("moments")}.textContent`),/Possible note to check/);
  await call("Browser.setDownloadBehavior",{behavior:"allow",downloadPath:directory},false);
  await js(`${q("saveFeedback")}.click()`);
  const file=path.join(directory,"Fretroom-Spanish-Romance-feedback.txt");
  for(let i=0;i<50&&!fs.existsSync(file);i++)await sleep(100);
  assert.match(fs.readFileSync(file,"utf8"),/G♯4/);
  await screenshot("classical-phone-note-feedback.png");
  const m4a=path.join(root,"Build/Validation/romance-phone.m4a");
  if(fs.existsSync(m4a)){
    await upload("#takeFile",m4a);await js(`${q("analyze")}.click()`);
    await until(`!${q("feedback")}.hidden && !${q("analyze")}.disabled`);
    assert.equal(await js(`${q("melodyValue")}.textContent`),"Recognized");
    console.log("M4A phone recording decoding, upload and analysis passed.");
  }
  assert.deepEqual(errors,[]);
  console.log("PASS: phone layouts, private API connection, real performance, transposition, inserted pause, changed note, slow playback, feedback download and actual OpenAI coaching.");
}).catch(error=>{console.error(error);process.exitCode=1;});
