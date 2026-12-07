"use strict";
async function decodeGuitarFile(file, context) {
 if(file.size>75_000_000)throw Error("Choose an audio file smaller than 75 MB.");
 let buffer;
 try{buffer=await context.decodeAudioData(await file.arrayBuffer());}
 catch(error){
  // Some phone recorders prepend an empty ADTS priming frame. Retry only when
  // another valid header follows it. The original file stays intact.
  const h=new Uint8Array(await file.slice(0,24).arrayBuffer());
  const sync=i=>h[i]===255 && (h[i+1]&246)===240;
  const length=((h[3]&3)<<11)|(h[4]<<3)|(h[5]>>5);
  const header=(h[1]&1)?7:9;
  if(!sync(0)||length<header||length>header+3||!sync(length))throw error;
  buffer=await context.decodeAudioData(await file.slice(length).arrayBuffer());
 }
 if(buffer.duration<2||buffer.duration>300)throw Error("Choose a recording between 2 seconds and 5 minutes.");
 let channel=0,strongest=-1;
 for(let i=0;i<buffer.numberOfChannels;i++){
  const data=buffer.getChannelData(i);let energy=0;
  for(let j=0;j<data.length;j+=8)energy+=data[j]*data[j];
  if(energy>strongest){channel=i;strongest=energy;}
 }
 return {pcm:buffer.getChannelData(channel),rate:buffer.sampleRate};
}
