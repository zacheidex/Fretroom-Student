const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {Tracker, assess, validate, meetsGoal, verifiedRecording} = require("../GuitarTeacherTwin/BrowserPractice/pitch.js");

function readSample() {
  const file=fs.readFileSync(path.join(__dirname,"../GuitarTeacherTwin/AudioResources/SampleTake.wav"));
  assert.equal(file.toString("ascii",8,12),"WAVE");
  let offset=12, rate, channels;
  while(offset+8<=file.length) {
    const type=file.toString("ascii",offset,offset+4), size=file.readUInt32LE(offset+4), start=offset+8;
    if(type==="fmt ") {channels=file.readUInt16LE(start+2);rate=file.readUInt32LE(start+4);assert.equal(file.readUInt16LE(start+14),16);}
    if(type==="data") {
      const count=Math.floor(size/(2*channels));
      return {rate, samples:Float32Array.from({length:count},(_,i)=>file.readInt16LE(start+i*2*channels)/32768)};
    }
    offset=start+size+(size%2);
  }
  assert.fail("Missing PCM data");
}

const target=[40,45,50,55,59,64].map((midi,beat)=>({midi,beat}));
test("browsers grade the original sampled take identically to the Apple audio pipeline",()=>{
  const {rate,samples}=readSample(), tracker=new Tracker(rate), hits=[];
  for(let i=0;i<samples.length;i+=977)hits.push(...tracker.consume(samples.subarray(i,i+977)));
  assert.deepEqual(hits.map(x=>Math.round(x.pitch)),[40,45,51,55,59,64]);
  const a=assess(target,hits,60);
  assert.equal(a.pitch,83);assert.equal(a.rhythm,80);assert.ok(Math.abs(a.rows[2].delta-0.264)<0.012);
});

test("missing openings, pickups, and input gain preserve the intended comparison",()=>{
  const hits=target.map(x=>({pitch:x.midi,time:x.beat+1,level:0.3}));
  assert.equal(assess(target,hits.slice(1),60).rows[0].hit,undefined);
  assert.equal(assess(target,[{pitch:70,time:0.3},...hits],60).extras,1);
  const marked=target.map(n=>({...n,level:0.15}));
  assert.ok(assess(marked,hits,60).rows.every(r=>Math.abs(r.accent)<0.001));
  const tracker=new Tracker(48000);
  assert.deepEqual(tracker.consume(new Float32Array(48000)),[]);
});

test("browser accepts the same course structure and rejects unplayable scores",()=>{
  const words={en:"Demo",zh:"示范",ko:"시범"};
  const pack={version:1,courseID:"c1",title:words,teacher:{id:"m",name:words,focus:"rhythm",cue:words,retryPercent:75},
    lessons:[{id:"lesson1",title:words,instruction:words,bpm:60,notes:target}]};
  assert.equal(validate(pack),true);
  const bad=structuredClone(pack);bad.lessons[0].notes[2].beat=1;
  assert.equal(validate(bad),false);
  assert.equal(validate({...pack,lessons:[]}),false);
});

test("ear training separates interval accuracy, the starting pitch and each course's goal",()=>{
  const notes=[55,57,59,57,55].map((midi,beat)=>({midi,beat}));
  const play=pitches=>pitches.map((pitch,time)=>({pitch,time}));
  const moved=assess(notes,play([56,58,60,58,56]),60);
  assert.equal(moved.intervalScore,100);assert.equal(moved.pitch,0);
  assert.equal(meetsGoal(moved,{notes},"ear",65),false);
  for(const shift of [-5,5]){
    const openStrings=assess(target,target.map(n=>({pitch:n.midi+shift,time:n.beat})),60);
    assert.equal(openStrings.intervalScore,100);assert.equal(openStrings.pitch,0);assert.equal(openStrings.rhythm,100);
  }
  const off=assess(notes,play([55,59,59,57,55]),60);
  assert.deepEqual(off.intervals[0],{index:1,expected:2,heard:4});
  assert.equal(off.intervalScore,50);
  const short=assess(notes,play([55,57,59,57]),60);
  assert.equal(short.intervalScore,75);
  assert.equal(meetsGoal(short,{notes},"ear",70),true);
  assert.equal(meetsGoal(short,{notes},"ear",82),false);
  const pickup=assess(notes,[{pitch:71,time:-0.5},...play([55,57,59,57,55])],60);
  assert.equal(pickup.intervalScore,80);
});

test("version two course recordings match their content IDs and lesson references",async()=>{
  const w={en:"Demo",zh:"示范",ko:"시범"}, data=Buffer.from("0000ftypM4A "+"x".repeat(32));
  const id=require("node:crypto").createHash("sha256").update(data).digest("hex");
  const clip=data.toString("base64");
  const lesson={id:"lesson",title:w,instruction:w,bpm:60,notes:target,recordingID:id};
  const pack={version:2,courseID:"c",title:w,teacher:{id:"sora",name:w,cue:w,focus:"ear",retryPercent:80},
    lessons:[lesson],practiceStyle:"echo",masteryTarget:90,recordings:{[id]:clip}};
  assert.equal(validate(pack),true);
  assert.deepEqual(Buffer.from(await verifiedRecording(clip,id)),data);
  await assert.rejects(verifiedRecording(Buffer.concat([data,Buffer.from([0])]).toString("base64"),id));
  assert.equal(validate({...pack,recordings:{}}),false);
  assert.equal(validate({...pack,lessons:[{...lesson,recordingID:null}]}),false);
  assert.equal(validate({...pack,practiceStyle:"other"}),false);assert.equal(validate({...pack,masteryTarget:21}),false);
});
