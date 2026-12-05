const test=require("node:test");
const assert=require("node:assert/strict");
const fs=require("node:fs");
const path=require("node:path");
const source=fs.readFileSync(path.join(__dirname,"../web/assist.js"),"utf8");
function harness(){
 let now=100000,loadFail=false,inferFail=false,spoken=[],lastUtterance,cancel=0,runCount=0,lastTensor=null,waitRun=null;
 const output=new Float32Array(84);output[0]=160;output[1]=160;output[2]=80;output[3]=90;output[4]=.9;
 const ort={env:{wasm:{}},InferenceSession:{create:async()=>{if(loadFail)throw Error("mock load failure");return {inputNames:["in"],outputNames:["out"],run:async(input)=>{runCount++;lastTensor=input.in;if(inferFail)throw Error("mock inference failure");if(waitRun)await waitRun;return {out:{data:output,dims:[1,84,1]}}}}}},Tensor:class{constructor(type,data,dims){Object.assign(this,{type,data,dims})}}};
 const speechSynthesis={cancel:()=>cancel++,speak:u=>{lastUtterance=u;spoken.push(u.text);}};const window={ort,speechSynthesis};
 class Image{constructor(){this.naturalWidth=640;this.naturalHeight=360}async decode(){}}
 const document={createElement:()=>({getContext:()=>({fillRect(){},drawImage(){},getImageData(){return {data:new Uint8ClampedArray(320*320*4).fill(127)}}})})};
 const Date={now:()=>now};const performance={now:()=>now};
 class SpeechSynthesisUtterance{constructor(text){this.text=text}}
 new Function("window","ort","speechSynthesis","SpeechSynthesisUtterance","Image","document","Date","performance","module",source)(window,ort,speechSynthesis,SpeechSynthesisUtterance,Image,document,Date,performance,undefined);
 return {window,state:()=>JSON.parse(window.smartAssistState()),flush:async()=>{for(let i=0;i<16;i++)await Promise.resolve()},advance:n=>now+=n,spoken,output,get utterance(){return lastUtterance},get cancel(){return cancel},get runs(){return runCount},get tensor(){return lastTensor},failLoad:v=>loadFail=v,failInfer:v=>inferFail=v,delay:p=>waitRun=p};
}
async function start(h){h.window.smartAssistEnable();await h.flush();}
test("load failure reports error and retries with Start alone",async()=>{const h=harness();h.failLoad(true);await start(h);assert.equal(h.state().error,true);assert.equal(h.state().ready,false);h.failLoad(false);await start(h);assert.equal(h.state().ready,true);});
test("inference failure reports error and retries with Start alone",async()=>{const h=harness();await start(h);h.failInfer(true);await h.window.smartAssistSubmit("fixture",1);assert.equal(h.state().error,true);assert.equal(h.state().busy,false);h.failInfer(false);await start(h);assert.equal(h.state().ready,true);await h.window.smartAssistSubmit("fixture",2);assert.equal(h.state().seq,2);});
test("frame counter and sequence",async()=>{const h=harness();await start(h);await h.window.smartAssistSubmit("fixture",1);assert.equal(h.state().seq,1);assert.equal(h.state().frames,1);assert.equal(h.state().detections[0].label,"person");});
test("RGB tensor shape and normalization",async()=>{const h=harness();await start(h);await h.window.smartAssistSubmit("fixture",1);assert.equal(h.tensor.dims.join(),"1,3,320,320");assert.ok(Math.abs(h.tensor.data[0]-127/255)<1e-6);});
test("speech request and cooldown",async()=>{const h=harness();await start(h);h.advance(4000);await h.window.smartAssistSubmit("fixture",1);assert.equal(h.spoken.at(-1),"person detected ahead.");const count=h.spoken.length;h.advance(1000);await h.window.smartAssistSubmit("fixture",2);assert.equal(h.spoken.length,count);h.advance(11000);await h.window.smartAssistSubmit("fixture",3);assert.equal(h.spoken.length,count+1);});
test("one in-flight frame and stop discards stale results",async()=>{const h=harness();await start(h);let release;h.delay(new Promise(r=>release=r));const p=h.window.smartAssistSubmit("fixture",5);await h.flush();assert.equal(h.state().busy,true);const count=h.runs;await h.window.smartAssistSubmit("fixture",6);assert.equal(h.runs,count);h.window.smartAssistDisable();release();await p;assert.equal(h.state().ready,false);assert.equal(h.state().detections.length,0);assert.notEqual(h.state().seq,5);});
test("manual stop and restart",async()=>{const h=harness();await start(h);h.window.smartAssistDisable();assert.equal(h.state().ready,false);await start(h);assert.equal(h.state().ready,true);});
test("no invalid tensor score accepted",()=>{const mod={exports:{}};new Function("module",source)(mod);const raw=new Float32Array(84);raw[0]=160;raw[1]=160;raw[2]=80;raw[3]=90;raw[4]=Infinity;assert.equal(mod.exports.decode(raw,[1,84,1],{width:640,height:360,scale:.5,padX:0,padY:70}).length,0);});
test("invalid tensor length and image metadata rejected",()=>{const mod={exports:{}};new Function("module",source)(mod);assert.throws(()=>mod.exports.decode(new Float32Array(1),[1,84,1],{width:640,height:360,scale:.5,padX:0,padY:70}));assert.throws(()=>mod.exports.decode(new Float32Array(84),[1,84,1],{width:640,height:360,scale:0,padX:0,padY:70}));});

test("duplicate suppression survives an intervening different announcement", async () => {
  const h = harness();
  await start(h);
  h.advance(4000);
  await h.window.smartAssistSubmit("fixture", 1);
  h.output[0] = 75;
  h.advance(3600);
  await h.window.smartAssistSubmit("fixture", 2);
  assert.equal(h.spoken.at(-1), "person detected on your left.");
  h.output[0] = 160;
  const count = h.spoken.length;
  h.advance(3600);
  await h.window.smartAssistSubmit("fixture", 3);
  assert.equal(h.spoken.length, count);
});

test("voice output failure is visible and muting preserves detector inference", async () => {
  const h = harness();
  await start(h);
  h.utterance.onerror({error: "synthesis-failed"});
  assert.equal(h.state().voiceStatus, "Speech output unavailable");
  const count = h.spoken.length;
  h.window.smartAssistSetVoice(false);
  h.advance(4000);
  await h.window.smartAssistSubmit("fixture", 1);
  assert.equal(h.state().seq, 1);
  assert.equal(h.state().voiceStatus, "Off");
  assert.equal(h.spoken.length, count);
});

test("Telugu, English and Hindi language selection confirms and localizes speech",async()=>{
 for(const [code,confirmation] of [["en","English is selected."],["te","తెలుగు భాష ఎంపిక చేయబడింది."],["hi","हिंदी भाषा चुनी गई है।"]]){
  const h=harness();assert.equal(h.window.smartAssistSelectLanguage(code),true);
  assert.equal(h.spoken.at(-1),confirmation);
  assert.equal(JSON.parse(h.window.smartAssistLanguageState()).selected,code);
  await start(h);h.advance(4000);await h.window.smartAssistSubmit("fixture",1);
  assert.match(h.spoken.at(-1),code==="te"?/వ్యక్తి/:code==="hi"?/व्यक्ति/:/person detected ahead/);
 }
});
test("voice language parser rejects ambiguous and unknown selections",()=>{
 const mod={exports:{}};new Function("module",source)(mod);
 for(const [input,code] of [["Telugu","te"],["I choose English","en"],["हिंदी","hi"],["తెలుగు","te"],["English or Hindi",null],["French",null]])assert.equal(mod.exports.parseLanguage(input),code);
});

test("startup speaks choices before listening and selects only from recognition",()=>{
 const requests=[], recognizers=[], timers=new Map();
 let nextId=0;
 class Recognition {
  constructor(){recognizers.push(this);}
  start(){this.started=true;}
  abort(){this.aborted=true;}
 }
 class Utterance{constructor(text){this.text=text;}}
 const speechSynthesis={cancel(){},speak(u){requests.push(u);},getVoices(){return [];}};
 const window={SpeechRecognition:Recognition,speechSynthesis,addEventListener(){}};
 new Function("window","speechSynthesis","SpeechSynthesisUtterance","setTimeout","clearTimeout","module",source)(window,speechSynthesis,Utterance,fn=>{timers.set(++nextId,fn);return nextId;},id=>timers.delete(id),undefined);
 window.smartAssistBeginLanguageSelection();
 assert.match(requests[0].text,/Telugu, English, or Hindi/);
 assert.equal(recognizers.length,0);
 requests[0].onend();
 assert.equal(recognizers[0].started,true);
 recognizers[0].onresult({resultIndex:0,results:[[{transcript:"Telugu"}]]});
 assert.equal(JSON.parse(window.smartAssistLanguageState()).selected,"te");
 assert.equal(requests.at(-1).lang,"te-IN");
 assert.equal(requests.at(-1).text,"తెలుగు భాష ఎంపిక చేయబడింది.");
 assert.equal(recognizers[0].aborted,true);
});

test("conversation intents and grounded localized replies",()=>{
 const m={exports:{}};new Function("module",source)(m);const {intentFor,describeScene}=m.exports;
 assert.equal(intentFor("change language to Hindi").lang,"hi");
 assert.equal(intentFor("తెలుగు భాష మార్చు").lang,"te");
 assert.equal(intentFor("कक्षा खोलो").scene,"classroom");
 assert.equal(intentFor("నా ముందు ఏముంది?").direction,"ahead");
 assert.equal(intentFor("बाईं ओर कितने लोग हैं").type,"count");
 assert.equal(intentFor("how far is the car").type,"distance");
 const ds=[{label:"person",direction:"ahead"},{label:"chair",direction:"left"}];
 assert.match(describeScene(ds,intentFor("what is ahead"),"te"),/వ్యక్తి/);
 assert.match(describeScene(ds,intentFor("what is on the left"),"hi"),/कुर्सी/);
 assert.match(describeScene(ds,intentFor("how many people"),"en"),/^1 matching/);
 assert.match(describeScene([],intentFor("what is ahead"),"en"),/does not mean/);
});

test("voice dialogue resumes microphone with newly selected locale and handles scene commands",()=>{
 const requests=[], recognizers=[], timers=new Map();let nextId=0;
 class Recognition{constructor(){recognizers.push(this);}start(){this.started=true;}abort(){this.aborted=true;}}
 class Utterance{constructor(text){this.text=text;}}
 const speechSynthesis={cancel(){},speak(u){requests.push(u);},getVoices(){return [];}};
 const window={SpeechRecognition:Recognition,speechSynthesis,addEventListener(){}};
 const set=(fn,ms)=>{timers.set(++nextId,{fn,ms});return nextId;};
 const clear=id=>timers.delete(id);
 const runNext=()=>{const entry=[...timers.entries()].sort((a,b)=>a[1].ms-b[1].ms)[0];assert.ok(entry);timers.delete(entry[0]);entry[1].fn();};
 new Function("window","speechSynthesis","SpeechSynthesisUtterance","setTimeout","clearTimeout","module",source)(window,speechSynthesis,Utterance,set,clear,undefined);
 window.smartAssistSelectLanguage("en");
 window.smartAssistStartConversation();
 requests.at(-1).onend();runNext();
 assert.equal(recognizers.at(-1).lang,"en-IN");
 recognizers.at(-1).onresult({resultIndex:0,results:[[{transcript:"switch to Hindi"}]]});
 assert.equal(requests.at(-1).lang,"hi-IN");assert.match(requests.at(-1).text,/हिंदी/);
 requests.at(-1).onend();runNext();assert.equal(recognizers.at(-1).lang,"hi-IN");
 recognizers.at(-1).onresult({resultIndex:0,results:[[{transcript:"सामने क्या है"}]]});
 assert.match(requests.at(-1).text,/कैमरा/);
 requests.at(-1).onend();runNext();
 recognizers.at(-1).onresult({resultIndex:0,results:[[{transcript:"कक्षा खोलो"}]]});
 const state=JSON.parse(window.smartAssistConversationState());
 assert.equal(state.action.scene,"classroom");assert.equal(requests.at(-1).lang,"hi-IN");
 window.smartAssistConsumeAction(state.action.id);assert.equal(JSON.parse(window.smartAssistConversationState()).action,null);
 window.smartAssistStopConversation();
});

test("scene changes discard an in-flight old frame without reloading the model or disabling AI",async()=>{
 const h=harness();await start(h);await h.window.smartAssistSubmit("fixture",1);
 let release;h.delay(new Promise(r=>release=r));
 const p=h.window.smartAssistSubmit("fixture",2);await h.flush();
 h.window.smartAssistSceneChanged();assert.equal(h.state().ready,true);assert.equal(h.state().seq,-1);assert.equal(h.state().detections.length,0);
 release();await p;assert.equal(h.state().seq,-1);assert.equal(h.state().busy,false);
 h.delay(null);await h.window.smartAssistSubmit("fixture",3);assert.equal(h.state().seq,3);assert.equal(h.state().frames,2);
});

test("distance queries and three-language ranged announcements",()=>{
 const m={exports:{}};new Function("module",source)(m);
 const {announce,intentFor,describeScene}=m.exports;
 const ds=[{label:"person",direction:"ahead",score:.9,distance_m:2.1},{label:"chair",direction:"left",score:.8,distance_m:3.4}];
 assert.match(announce(ds[0],"en"),/2.0 meters/);
 assert.match(announce(ds[0],"te"),/2.0 మీటర్ల/);
 assert.match(announce(ds[0],"hi"),/2.0 मीटर/);
 assert.equal(intentFor("how far is the chair").object,"chair");
 assert.match(describeScene(ds,intentFor("how far is the chair"),"en"),/chair.*3.5 meters/);
 assert.match(describeScene([{label:"person",direction:"ahead",distance_m:null}],intentFor("how far is the person"),"en"),/unavailable/);
 assert.equal(intentFor("is it safe to cross").type,"navigation");
});
test("deferred speech waits for matching depth result and rejects stale frames",async()=>{
 const h=harness();await start(h);h.advance(4000);
 const before=h.spoken.length;
 await h.window.smartAssistSubmit("fixture",1,true);
 assert.equal(h.spoken.length,before);
 const data=h.state().detections.map(d=>({...d,distance_m:2.4,distance_source:"simulator_collision_range"}));
 assert.equal(h.window.smartAssistAcceptDepth(0,JSON.stringify(data),true),false);
 assert.equal(h.window.smartAssistAcceptDepth(1,JSON.stringify(data),true),true);
 assert.match(h.spoken.at(-1),/2.5 meters/);
 assert.equal(h.window.smartAssistAcceptDepth(1,JSON.stringify(data),true),false);
});

test("nearest measured obstacle outranks farther central and unmeasured detections",()=>{
 const m={exports:{}};new Function("module",source)(m);
 const ds=[{label:"person",direction:"ahead",score:.95,distance_m:7},{label:"chair",direction:"left",score:.55,distance_m:.8},{label:"car",direction:"ahead",score:.99,distance_m:null}];
 assert.equal(m.exports.prioritize(ds)[0].label,"chair");
});
