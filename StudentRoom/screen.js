(() => {
 const byId=id=>document.getElementById(id);
 const wide=matchMedia("(min-width:850px)");
 const nav=document.querySelector("nav"),header=document.querySelector("header");
 const buttons=[...document.querySelectorAll("[data-jump]")];
 function choose(id) {
  for(const button of buttons) {
   const active=button.dataset.jump===id;
   button.setAttribute("aria-pressed",String(active));
   byId(button.dataset.jump).parentElement.classList.toggle("active-section",active);
  }
 }
 for(const button of buttons) {
  const original=button.onclick;
  button.onclick=()=>{choose(button.dataset.jump);if(!wide.matches)original();};
 }
 choose("tipsTitle");
 function size(){if(wide.matches)header.insertBefore(nav,byId("headerLabel"));else document.body.append(nav);}
 wide.addEventListener("change",size);size();
 const full=byId("screenMode");
 full.hidden=!document.documentElement.requestFullscreen;
 full.onclick=async()=>{try{if(document.fullscreenElement)await document.exitFullscreen();else await document.documentElement.requestFullscreen();}catch{}};
 document.addEventListener("fullscreenchange",()=>full.textContent=document.fullscreenElement?"Exit full screen":"Full screen");
 const wave=byId("roomWave"),g=wave.getContext("2d");
 function draw(){
  const isSample=byId("takes").value==="romance-example";wave.hidden=!isSample;
  if(!isSample)return;
  const w=wave.width,h=wave.height,peaks=StudentMedia.wave;
  g.clearRect(0,0,w,h);g.fillStyle="#315541";
  peaks.forEach((v,i)=>{const n=Math.max(2,v*(h-4));g.fillRect(w*i/peaks.length,(h-n)/2,w/peaks.length*.72,n);});
 }
 wave.setAttribute("aria-label","Waveform of the example performance");
 new MutationObserver(draw).observe(byId("takes"),{childList:true});
 byId("takes").addEventListener("change",draw);
 if(window.webkit?.messageHandlers?.studentAudio){
  byId("studioSettings").hidden=false;
  const address=byId("studioAddress");
  try{address.value=localStorage.getItem("fretroom.studio.address")||"";}catch{}
  address.onchange=()=>{try{localStorage.setItem("fretroom.studio.address",address.value.trim());}catch{}};
 }
 const picker=byId("importFile");
 byId("importTake").onclick=()=>picker.click();
 picker.onchange=async()=>{const file=picker.files[0];picker.value="";await window.roomImport(file);};
 const practice=window.Fretroom.event;
 window.Fretroom.event=e=>{practice(e);if(e.type==="takes")draw();};
 document.querySelector('[data-tab="record"]').click();
 byId("tryExample").click();
 draw();
 requestAnimationFrame(()=>window.scrollTo(0,0));
})();
