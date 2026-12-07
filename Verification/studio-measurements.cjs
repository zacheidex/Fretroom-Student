const fs=require("node:fs"),path=require("node:path"),vm=require("node:vm"),assert=require("node:assert/strict");
const root=path.join(__dirname,".."), box=vm.createContext({window:{}});
for(const file of ["review","pulse"])vm.runInContext(fs.readFileSync(path.join(root,"StudentRoom",file+".js"),"utf8"),box);
const Studio=box.window.GuitarStudio, Pulse=vm.runInContext("RoomPulse",box);
function fromWav(file){
 const b=fs.readFileSync(file),d=b.indexOf("data")+8,rate=b.readUInt32LE(24),len=Math.min(30*rate,b.readUInt32LE(d-4)/2);
 assert.equal(b.readUInt16LE(22),1);assert.equal(b.readUInt16LE(34),16);
 return {rate,pcm:Float32Array.from({length:len},(_,i)=>b.readInt16LE(d+i*2)/32768)};
}
function analyze({pcm,rate}){
 const pulse=new Pulse(rate,0);pulse.consume(pcm);
 return {duration:pcm.length/rate,rms:Math.sqrt(pcm.reduce((a,v)=>a+v*v,0)/pcm.length),hits:pulse.hits,novelty:pulse.novelty,tonalFraction:pulse.tonalFraction,
  levels:Studio.levels(pcm,rate),clipFraction:pcm.filter(x=>Math.abs(x)>=.995).length/pcm.length};
}
const sample=fromWav(path.join(root,"GuitarTeacherTwin/AudioResources/SpanishRomanceDemo.wav"));
const stats=Studio.timing(analyze(sample));
assert.ok(stats.hits>40 && stats.mid>100 && stats.mid<300);
const assigned=Studio.review("classical",stats,"Goal: PIMA at 100 BPM. Sixteenth notes.");
assert.match(assigned.rows.flat().join(" "),/150 ms/);
const fixtures=path.join(root,"Build/PulseValidation");
if(fs.existsSync(path.join(fixtures,"pulsed-noise.wav"))){
 const noise=fromWav(path.join(fixtures,"pulsed-noise.wav"));
 assert.equal(Studio.timing(analyze(noise)).hits,0);
 const silent=analyze(fromWav(path.join(fixtures,"silence.wav")));
 assert.equal(Studio.review("classical",Studio.timing(silent),"tremolo").title,"Too quiet to review");
}
console.log("Recorded classical plucks, quiet control and lesson tempo passed.");
// Optional IDMT-SMT-GUITAR dataset4 WAV/CSV pairs. Pair detections and labels once, within 50 ms.
if(process.argv[2]){
 const dir=process.argv[2];let paired=0,allHits=0,allLabels=0;
 for(const f of fs.readdirSync(dir).filter(n=>n.endsWith(".wav")).sort()){
  const measured=analyze(fromWav(path.join(dir,f))), hits=Studio.pluckTimes(measured);
  const labels=fs.readFileSync(path.join(dir,f.replace(/\.wav$/,".csv")),"utf8").trim().split(/\r?\n/).map(l=>Number(l.split(",")[0])).filter(t=>t>=0&&t<measured.duration);
  const remaining=new Set(hits);let count=0;
  for(const t of labels){
   const best=[...remaining].sort((a,b)=>Math.abs(a-t)-Math.abs(b-t))[0];
   if(Math.abs(best-t)<=.05){count++;remaining.delete(best);}
  }
  console.log(f,JSON.stringify({matched:count,detected:hits.length,annotated:labels.length}));paired+=count;allHits+=hits.length;allLabels+=labels.length;
 }
 console.log("Aggregate precision", (paired/allHits).toFixed(3),"recall",(paired/allLabels).toFixed(3),"matched",paired,"detected",allHits,"annotated",allLabels);
}
