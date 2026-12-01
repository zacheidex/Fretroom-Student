const {spawn}=require("node:child_process");
const fs=require("node:fs");
const os=require("node:os");
const path=require("node:path");
const sleep=ms=>new Promise(resolve=>setTimeout(resolve,ms));

module.exports=async function withChrome(task, extraFlags=[]){
  const directory=fs.mkdtempSync(path.join(os.tmpdir(),"fretroom-browser-check-"));
  const chrome=spawn(process.env.CHROME_BIN||"google-chrome",["--headless=new","--mute-audio","--no-first-run","--disable-background-networking","--disable-extensions",
    ...extraFlags,"--remote-debugging-pipe","--user-data-dir="+directory,"about:blank"],{stdio:["ignore","ignore","ignore","pipe","pipe"]});
  let count=0,buffer=Buffer.alloc(0),session;
  const pending=new Map(),errors=[];
  chrome.stdio[4].on("data",chunk=>{
    buffer=Buffer.concat([buffer,chunk]);
    for(let end;(end=buffer.indexOf(0))!==-1;){
      const message=JSON.parse(buffer.toString("utf8",0,end));buffer=buffer.subarray(end+1);
      if(message.method==="Runtime.exceptionThrown")errors.push(message.params.exceptionDetails.text);
      const job=pending.get(message.id);
      if(job){pending.delete(message.id);clearTimeout(job.timer);message.error?job.reject(new Error(message.error.message)):job.resolve(message.result);}
    }
  });
  function call(method,params={},inTab=true){
    const id=++count;
    return new Promise((resolve,reject)=>{
      const timer=setTimeout(()=>{pending.delete(id);reject(new Error("Timed out: "+method));},20000);
      pending.set(id,{resolve,reject,timer});chrome.stdio[3].write(JSON.stringify({id,method,params,sessionId:inTab?session:undefined})+"\0");
    });
  }
  async function js(expression){
    const result=await call("Runtime.evaluate",{expression,returnByValue:true,awaitPromise:true,userGesture:true});
    if(result.exceptionDetails)throw new Error(result.exceptionDetails.exception?.description||result.exceptionDetails.text);
    return result.result.value;
  }
  async function until(expression,timeout=90000){
    const start=Date.now();
    while(Date.now()-start<timeout){if(await js(expression))return;await sleep(150);}
    throw new Error("Condition failed: "+expression+"; "+await js("document.querySelector('#status')?.textContent"));
  }
  async function upload(selector,file){
    const {root}=await call("DOM.getDocument");
    const {nodeId}=await call("DOM.querySelector",{nodeId:root.nodeId,selector});
    await call("DOM.setFileInputFiles",{nodeId,files:[path.resolve(file)]});
  }
  try{
    const {targetId}=await call("Target.createTarget",{url:"about:blank"},false);
    session=(await call("Target.attachToTarget",{targetId,flatten:true},false)).sessionId;
    await call("Runtime.enable");await call("Page.enable");
    await task({call,js,until,upload,errors,directory,sleep});
  }finally{
    try{await call("Browser.close",{},false);}catch{}
    chrome.kill();await sleep(250);fs.rmSync(directory,{recursive:true,force:true,maxRetries:3});
  }
};
