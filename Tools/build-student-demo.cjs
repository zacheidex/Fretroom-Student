// Build the student classroom on Linux, macOS or Windows without Xcode or npm dependencies.
const fs = require("node:fs");
const path = require("node:path");
const crypto = require("node:crypto");
const root = path.resolve(__dirname, "..");
const source = path.join(root, "GuitarTeacherTwin");
const output = path.join(root, "Build", "AndroidStudentDemo");
const read = file => fs.readFileSync(path.join(source, file));
let html = read("BrowserPractice/index.html").toString();
for (const name of ["pitch", "room"]) {
  const script = read(`BrowserPractice/${name}.js`).toString().replace(/<\/script/gi, "<\\/script");
  html = html.replace(`<script src="${name}.js"></script>`, () => `<script>\n${script}\n</script>`);
}
html = html.replace("../Assets.xcassets/TeacherPortrait.imageset/jun-studio.jpg",
  "data:image/jpeg;base64," + read("Assets.xcassets/TeacherPortrait.imageset/jun-studio.jpg").toString("base64"));
html = html.replace('<script id="sampleTake" type="application/octet-stream"></script>',
  () => '<script id="sampleTake" type="application/octet-stream">' + read("AudioResources/SampleTake.wav").toString("base64") + '</script>');
html = html.replace('<main><h1', '<main><p style="margin-top:16px"><a href="./classical.html" style="color:#254739">Spanish Romance · classical practice →</a></p><h1');
const classical=read("BrowserPractice/classical.html").toString().replace('<script src="classical.js"></script>',
  () => '<script>\n'+read("BrowserPractice/classical.js").toString().replace(/<\/script/gi,"<\\/script")+'\n</script>');
// Keep the same HTML usable as a standalone file; installation and caching are HTTPS enhancements.
html = html.replace("</body>", `<script>
if (location.protocol === "https:" || location.hostname === "localhost" || location.hostname === "127.0.0.1") {
  const manifest = document.createElement("link"); manifest.rel="manifest"; manifest.href="./manifest.webmanifest"; document.head.append(manifest);
  if ("serviceWorker" in navigator) navigator.serviceWorker.register("./sw.js").catch(() => {});
}
</script></body>`);
const icon = read("Assets.xcassets/AppIcon.appiconset/mac-512.png");
const manifest = JSON.stringify({id:"./",name:"Fretroom Student",short_name:"Fretroom",start_url:"./index.html",scope:"./",
  display:"standalone",background_color:"#f7f4ed",theme_color:"#203d32",lang:"en",
  icons:[{src:"./icon-512.png",sizes:"512x512",type:"image/png",purpose:"any"}]}, null, 2);
const version = crypto.createHash("sha256").update(html).update(classical).update(icon).update(manifest).digest("hex").slice(0,16);
const worker = `"use strict";
const prefix="fretroom-student:"+self.registration.scope+":";
const name=prefix+${JSON.stringify(version)};
const files=["./index.html","./manifest.webmanifest","./icon-512.png"];
self.addEventListener("install",event=>event.waitUntil(caches.open(name).then(cache=>cache.addAll(files))));
self.addEventListener("activate",event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(key=>key.startsWith(prefix)&&key!==name).map(key=>caches.delete(key))))));
self.addEventListener("fetch",event=>{
  if(event.request.method!=="GET")return;
  const url=new URL(event.request.url);
  const allowed=files.map(file=>new URL(file,self.registration.scope).href);
  if(url.href===self.registration.scope)url.pathname+="index.html";
  if(!allowed.includes(url.href))return;
  event.respondWith(caches.open(name).then(async cache=>(await cache.match(url.href))||fetch(event.request)));
});
`;
fs.mkdirSync(output, {recursive:true});
for (const [name, data] of Object.entries({"index.html":html,"classical.html":classical,"manifest.webmanifest":manifest,"sw.js":worker,"icon-512.png":icon})) {
  fs.writeFileSync(path.join(output,name),data);
}
fs.copyFileSync(path.join(source,"AudioResources/AudioCredits.txt"),path.join(output,"AudioCredits.txt"));
for (const name of ["SpanishRomanceDemo.wav","SpanishRomancePauseDemo.wav"]) {
  if (fs.existsSync(path.join(source,"AudioResources",name))) fs.copyFileSync(path.join(source,"AudioResources",name),path.join(output,name));
}
fs.writeFileSync(path.join(output,"README.txt"), `Fretroom student demo

Spanish Romance: classical.html requires the private Python analysis server in
the repository. Serve it with Tools/serve-student-private.py; see ANDROID.md for
setup. A static HTML host alone cannot analyze classical takes. Audio goes to
your private computer; only measured summaries go to optional OpenAI coaching.

Single-note lessons (index.html):
Open index.html in a full browser. For reliable Android microphone access and
home-screen installation, serve this folder over HTTPS and open its URL in Chrome.

Tap Analyze sample recording for a demonstration without a guitar: the real audio
analysis gives 83% pitch accuracy and 80% rhythm accuracy, with a wrong third note
and a late attack. Tap Try it slower, then Hear example to demonstrate practice.
The sample is labeled and cannot be submitted as a student's own performance.

Start listening uses your microphone with permission. Choose audio analyzes a
recording. Open course imports a teacher's .fretroom assignment. Audio is processed
locally in the browser for single-note lessons. See AudioCredits.txt for attribution.

This is a student web demo, not an Android APK. Teacher authoring, student
management and live chord recognition are not included.
`);
console.log(`Built ${path.join(output,"index.html")} (${Buffer.byteLength(html)} bytes)`);
