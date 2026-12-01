const RoomMedian = values => {
 if (!values.length) return 0;
 const a = [...values].sort((x,y) => x-y);
 return (a[(a.length-1)>>1]+a[a.length>>1])/2;
};

// Offline take feedback uses only the attacks measured in this recording.
window.roomLocalReview=(take,ids)=>{
 const quiet=take.rms<.0006, hits=take.hits;
 const gaps=hits.slice(1).map((t,i)=>t-hits[i]),gap=RoomMedian(gaps);
 const variation=gap?RoomMedian(gaps.map(x=>Math.abs(x-gap)))/gap:1;
 const measured=!quiet && hits.length>=12 && gap>=.1 && gap<=.6 && variation<.3;
 const bpm=measured?Math.round(20/gap):null;
 const moments=measured?gaps.flatMap((span,i)=>span>Math.max(.35,gap*1.7)&&hits[i]>.6&&hits[i+1]<Math.min(take.duration,30)-.6?
  [{time:hits[i],end:hits[i+1],gap_ms:Math.round(span*1000),label:"Longer space between plucks"}]:[]).sort((a,b)=>b.gap_ms-a.gap_ms).slice(0,3):[];
 const marker=moments[0],opening=hits.find(t=>t>=.1&&t<29);
 const first=Number.isFinite(opening)?{time:opening,label:"Opening attack"}:null;
 const summary=quiet?"The recording is too quiet to measure reliably. Move closer and try again.":measured?
  "The on-device review estimated the spacing between attacks in the opening.":"A steady pulse could not be estimated in this opening.";
 const profiles={
  jun:["Play the opening melody by itself. Listen for a clear change between its first two different pitches.","Play the first two melody notes separately, then connect them.",first],
  maya:[measured?`Typical spacing was ${Math.round(gap*1000)} ms. Tap three subdivisions through the first two bars.`:"Tap a slow beat on playback and count the subdivisions that you hear.","On one chord, count three plucks per beat for two bars.",marker||first],
  theo:[marker?`Listen around ${marker.time.toFixed(1)} s. Decide whether that longer space is where you want the phrase to breathe.`:"Listen to the end of the opening phrase. Which note would you let ring a little longer?","Play the melody alone and choose one place for it to breathe.",marker||first],
  sora:["Hum the first pitch change you hear, then find those two notes on one string.","Sing two notes from memory before playing them on the guitar.",first]};
 const coaches={};
 for(const id of ids){
  const [observation,drill,point]=profiles[id],profile=RomanceExample.teachers[id];
  coaches[id]={teacher_id:id,teacher_name:profile.teacher_name,teacher_focus:profile.teacher_focus,
   observation:quiet?summary:observation,listening_point:quiet?null:point,source:"on-device",
   caveat:"On-device timing estimate. Check highlighted moments by ear.",
   practice:["Replay the opening phrase once.",drill,"Record the same two bars and compare them with this take."]};
 }
 return {status:quiet?"too_quiet":"analyzed",summary,moments,coaches,
  timing:{estimated_bpm:bpm,typical_gap_ms:measured?Math.round(gap*1000):null},
  melody:{status:"not_requested"},recording:{}};
};
