// Spectral-flux onset detection for the student room. Work on the sample clock
// so rendering delays never add, remove, or move measured attacks.
class RoomPulse {
 constructor(rate, start, click=false, metal=false) {
  this.stride=Math.max(1,Math.round(rate/16000));
  this.rate=rate/this.stride;
  this.start=start; this.click=click; this.metal=metal;this.activeFrames=0;this.tonalFrames=0;
  this.window=new Float64Array(1024);
  this.hann=this.window.map((_,i)=>.5-.5*Math.cos(2*Math.PI*i/1023));
  // Offline reviews can use neighboring frames. The live detector remains causal.
  this.logFrames=start===0?[0,1,2].map(()=>new Float64Array(513)):null;
  this.novelty={first:768/this.rate,step:128/this.rate,values:[]};this.frameIndex=0;
  this.previous=new Float64Array(512);this.real=new Float64Array(1024);this.imag=new Float64Array(1024);
  this.total=0; this.sum=0; this.samples=0; this.energy=0; this.noise=.0002;
  this.history=[]; this.hits=[]; this.candidate=-Infinity;
  this.prior={flux:0,threshold:1,time:-1,level:0,flatness:1};this.before=0;
  const frequencies=click?[75,75,3500,3500,3500,7000]:[];
  this.filters=frequencies.map(hz=>{
   const w=2*Math.PI*hz/rate, hi=hz===75, alpha=Math.sin(w)/(hi?Math.SQRT2:2), norm=1/(1+alpha);
   const b0=hi?(1+Math.cos(w))*.5*norm:norm, a1=-2*Math.cos(w)*norm;
   return {b0,b1:hi?-2*b0:a1,a1,a2:(1-alpha)*norm,z1:0,z2:0};
  });
 }
 get tonalFraction(){return this.tonalFrames/Math.max(1,this.activeFrames);}
 consume(input) {
  for(let x of input) {
   for(const f of this.filters) {
    const v=f.b0*x+f.z1; f.z1=f.b1*x-f.a1*v+f.z2; f.z2=f.b0*x-f.a2*v; x=v;
   }
   this.sum+=x;
   if(++this.samples<this.stride) continue;
   const v=this.sum/this.stride;this.samples=this.sum=0;
   this.window[this.total%1024]=v;this.total++;this.energy+=v*v;
   if(this.total%128===0){if(this.total>=1024)this.analyze();this.energy=0;}
  }
 }
 analyze() {
  const n=1024,r=this.real,im=this.imag,sec=this.total/this.rate,level=Math.sqrt(this.energy/128);
  const calibration=this.click?2:this.start;
  if(sec<calibration)this.noise=.96*this.noise+.04*level;
  if(level<this.noise)this.noise=.98*this.noise+.02*level;
  for(let i=0,j=0;i<n;i++){
   r[j]=this.window[(this.total+i)%n]*this.hann[i];im[j]=0;
   let bit=n>>1;while(bit && j&bit){j^=bit;bit>>=1;}j^=bit;
  }
  for(let size=2;size<=n;size*=2){
   const angle=-2*Math.PI/size,wr=Math.cos(angle),wi=Math.sin(angle);
   for(let base=0;base<n;base+=size){
    let ur=1,ui=0;
    for(let j=0;j<size/2;j++){
     const a=base+j,b=a+size/2,vr=r[b]*ur-im[b]*ui,vi=r[b]*ui+im[b]*ur;
     r[b]=r[a]-vr;im[b]=im[a]-vi;r[a]+=vr;im[a]+=vi;
     const next=ur*wr-ui*wi;ui=ur*wi+ui*wr;ur=next;
    }
   }
  }
  const logs=this.logFrames?.[this.frameIndex%3];
  const past=this.logFrames?.[(this.frameIndex+1)%3];
  let novelty=0;
  let flux=0,mags=0,power=0,log=0,bins=0;
  for(let i=1;i<n/2;i++){
   const hz=i*this.rate/n;if(hz<65||hz>5000)continue;
   const p=r[i]*r[i]+im[i]*im[i],v=Math.sqrt(Math.max(0,Math.sqrt(p)-(this.click?n*.00015:0)));
   if(logs){
    logs[i]=Math.log1p(2*Math.sqrt(p));
    novelty+=Math.max(0,logs[i]-Math.max(past[i-1],past[i],past[i+1]));
   }
   power+=p;log+=Math.log(Math.max(1e-18,p));bins++;
   flux+=Math.max(0,v-this.previous[i]);mags+=v;this.previous[i]=v;
  }
  if(logs && this.frameIndex>=2)this.novelty.values.push(novelty/bins);
  this.frameIndex++;
  flux/=Math.max(1e-9,mags);
  const flatness=Math.exp(log/bins)/Math.max(1e-18,power/bins);
  if(level>.001){this.activeFrames++;if(flatness<.27)this.tonalFrames++;}
  const prior=this.prior, last=this.hits.at(-1)??-100, loud=prior.level>Math.max(.0008,this.noise*2.4);
  if(prior.flux>this.before && prior.flux>=flux && prior.flux>prior.threshold && loud &&
     prior.time>=this.start-(this.click?n/(2*this.rate):0) && prior.time-last>.075)this.candidate=prior.time;
  if(prior.time-this.candidate<=(this.click ? .032 : this.metal ? .070 : 0) && loud && prior.flatness<(this.click?.001:this.metal?.30:.025)){
   this.hits.push(this.candidate);this.candidate=-Infinity;
  }
  const mid=RoomMedian(this.history),mad=RoomMedian(this.history.map(x=>Math.abs(x-mid)));
  this.before=prior.flux;
  this.prior={flux,threshold:Math.max(.06,mid+3.2*Math.max(.002,mad)),time:sec-n/(2*this.rate),
   level,flatness};
  this.history.push(flux);if(this.history.length>64)this.history.shift();
 }
}
