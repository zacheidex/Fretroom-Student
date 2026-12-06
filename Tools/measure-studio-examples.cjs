// Run after replacing a bundled PCM example. Both clients use the same snapshot.
const fs=require("node:fs"), path=require("node:path"), vm=require("node:vm"), crypto=require("node:crypto");
const root=path.resolve(__dirname,".."), box=vm.createContext({window:{}});
for (const file of ["review","pulse"]) vm.runInContext(fs.readFileSync(path.join(root,"StudentRoom",file+".js"),"utf8"),box);
const Detector=vm.runInContext("RoomPulse",box), output={};
for(const [id,file] of [["romance-example","SpanishRomanceDemo.wav"],["metal-example","MetalStudy.wav"],["note-example","RomanceNoteStudy.wav"]]){
 const wav=fs.readFileSync(path.join(root,"GuitarTeacherTwin/AudioResources",file));
 const start=wav.indexOf("data")+8, rate=wav.readUInt32LE(24), length=wav.readUInt32LE(start-4)/2;
 const samples=Float32Array.from({length},(_,i)=>wav.readInt16LE(start+i*2)/32768);
 const detector=new Detector(rate,0);detector.consume(samples);
 const rms=Math.sqrt(samples.reduce((sum,x)=>sum+x*x,0)/length);
 output[id]={duration:length/rate,rms,novelty:{...detector.novelty,values:detector.novelty.values.map(v=>+v.toFixed(6))},tonalFraction:detector.tonalFraction,levels:box.window.GuitarStudio.levels(samples,rate).map(v=>+v.toFixed(5)),hits:detector.hits.map(t=>Number(t.toFixed(4))),clipFraction:samples.filter(x=>Math.abs(x)>=.995).length/length,
  audio_sha256:crypto.createHash("sha256").update(wav).digest("hex")};
}
fs.writeFileSync(path.join(root,"Android/student-examples.json"),JSON.stringify(output,null,2)+"\n");
