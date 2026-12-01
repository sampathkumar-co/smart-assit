const { chromium } = require("playwright");
const fs = require("node:fs");
(async()=>{
 const evidence="evidence";fs.mkdirSync(evidence,{recursive:true});
 const browser=await chromium.launch({headless:true,args:["--use-angle=swiftshader","--enable-unsafe-swiftshader","--disable-dev-shm-usage"]});
 const page=await browser.newPage({viewport:{width:1100,height:650}});
 const errors=[];
 page.on("pageerror",e=>errors.push(e.message));
 page.on("console",m=>{if(m.type()==="error")errors.push(m.text());});
 try{
   await page.addInitScript(()=>{window.__smartAssistSmoke=true;});
   await page.goto("http://127.0.0.1:8765/index.html",{timeout:120000});
   await page.waitForFunction(()=>{
     if(typeof window.smartAssistState!=="function")return false;
     const s=JSON.parse(window.smartAssistState());
     return s.error||s.frames>=2;
   },null,{timeout:180000});
   const state=await page.evaluate(()=>JSON.parse(window.smartAssistState()));
   fs.writeFileSync(evidence+"/browser-state.json",JSON.stringify({state,errors},null,2));
   await page.screenshot({path:evidence+"/simulator.png"});
   if(state.error||state.frames<2)throw Error("Camera-to-AI smoke failed: "+state.status);
   if(errors.some(e=>/SCRIPT ERROR|Parse Error/.test(e)))throw Error(errors.join("\n"));
   console.log("Real simulator RGB inference completed:",state.frames,"frames; detections:",state.detections);
   // Zero detections can establish pipeline operation, not detection accuracy.
 }catch(e){
   await page.screenshot({path:evidence+"/failure.png"}).catch(()=>{});
   fs.writeFileSync(evidence+"/browser-errors.json",JSON.stringify({error:String(e),errors},null,2));
   throw e;
 }finally{await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
