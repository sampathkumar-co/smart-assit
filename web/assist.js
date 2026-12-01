/* Smart Assit: inference exclusively on rendered RGB pixels, no scene metadata. */
"use strict";
const LABELS = "person,bicycle,car,motorcycle,airplane,bus,train,truck,boat,traffic light,fire hydrant,stop sign,parking meter,bench,bird,cat,dog,horse,sheep,cow,elephant,bear,zebra,giraffe,backpack,umbrella,handbag,tie,suitcase,frisbee,skis,snowboard,sports ball,kite,baseball bat,baseball glove,skateboard,surfboard,tennis racket,bottle,wine glass,cup,fork,knife,spoon,bowl,banana,apple,sandwich,orange,broccoli,carrot,hot dog,pizza,donut,cake,chair,couch,potted plant,bed,dining table,toilet,tv,laptop,mouse,remote,keyboard,cell phone,microwave,oven,toaster,sink,refrigerator,book,clock,vase,scissors,teddy bear,hair drier,toothbrush".split(",");
const clamp = (v,lo,hi) => Math.max(lo,Math.min(hi,v));
function iou(a,b) {
  const w = Math.max(0,Math.min(a[2],b[2])-Math.max(a[0],b[0]));
  const h = Math.max(0,Math.min(a[3],b[3])-Math.max(a[1],b[1]));
  const inter=w*h;
  return inter/Math.max(1e-9,(a[2]-a[0])*(a[3]-a[1])+(b[2]-b[0])*(b[3]-b[1])-inter);
}
function direction(box) {
  const center=(box[0]+box[2])/2;
  return center<1/3?"left":center>2/3?"right":"ahead";
}
function decode(data,dims,meta,threshold=.35) {
  if(dims.length!==3 || dims[0]!==1 || (dims[1]!==84 && dims[2]!==84)) throw Error("Unexpected YOLOv8 output shape: "+dims);
  const transposed=dims[1]!==84, n=transposed?dims[1]:dims[2];
  if(!Number.isInteger(n)||n<0||data.length!==84*n)throw Error("Invalid YOLOv8 output length");
  if(![meta.width,meta.height,meta.scale].every(v=>Number.isFinite(v)&&v>0)||![meta.padX,meta.padY].every(Number.isFinite))throw Error("Invalid image metadata");
  const at=(c,i)=>data[transposed?i*84+c:c*n+i];
  const candidates=[];
  for(let i=0;i<n;i++){
    let score=threshold, cls=-1;
    for(let c=0;c<80;c++){const p=at(c+4,i); if(Number.isFinite(p)&&p<=1&&p>score){score=p;cls=c;}}
    if(cls<0)continue;
    const x=at(0,i),y=at(1,i),w=at(2,i),h=at(3,i);
    const box=[clamp((x-w/2-meta.padX)/meta.scale/meta.width,0,1),clamp((y-h/2-meta.padY)/meta.scale/meta.height,0,1),clamp((x+w/2-meta.padX)/meta.scale/meta.width,0,1),clamp((y+h/2-meta.padY)/meta.scale/meta.height,0,1)];
    if(!box.every(Number.isFinite)||box[2]<=box[0]||box[3]<=box[1])continue;
    candidates.push({box,score,cls,label:LABELS[cls],direction:direction(box)});
  }
  candidates.sort((a,b)=>b.score-a.score);
  const kept=[];
  for(const c of candidates.slice(0,300)){
    if(!kept.some(k=>k.cls===c.cls&&iou(k.box,c.box)>.45))kept.push(c);
    if(kept.length===20)break;
  }
  return kept;
}
function announce(d){
  return d.label + (d.direction==="ahead"?" detected ahead.":" detected on your "+d.direction+".");
}
if(typeof module!=="undefined") module.exports={decode,direction,iou,announce,LABELS};
if(typeof window!=="undefined"){
  const state={status:"AI not started",ready:false,busy:false,error:false,seq:-1,detections:[],frames:0,latencyMs:null,voiceEnabled:true,voiceAvailable:"speechSynthesis" in window,voiceStatus:"On"};
  let session=null,loading=null,enabled=false,generation=0,lastVoice=-Infinity;
  const spokenAt=new Map();
  function say(message,force=false){
    if(!enabled||!state.voiceEnabled||!state.voiceAvailable)return;
    const now=Date.now();
    if(!force&&(now-lastVoice<3500||(now-(spokenAt.get(message)??-Infinity)<10000)))return;
    lastVoice=now;spokenAt.set(message,now);
    const u=new SpeechSynthesisUtterance(message);
    u.lang="en";u.rate=1;
    const voiceGeneration=generation;
    u.onstart=()=>{if(state.voiceEnabled&&generation===voiceGeneration)state.voiceStatus="On";};
    u.onerror=event=>{
      if(state.voiceEnabled&&generation===voiceGeneration&&!["interrupted","canceled"].includes(event.error)){
        state.voiceStatus=event.error==="not-allowed"?"Click Start to enable speech":"Speech output unavailable";
      }
    };
    speechSynthesis.cancel();speechSynthesis.speak(u);
  }
  async function load(){
    if(session)return session;
    if(!loading)loading=(async()=>{
      if(!window.ort)throw Error("ONNX Runtime script unavailable");
      ort.env.wasm.numThreads=1;
      ort.env.wasm.proxy=true;
      ort.env.wasm.wasmPaths=typeof document.baseURI==="string"?new URL("ort/",document.baseURI).href:"ort/";
      session=await ort.InferenceSession.create("./yolov8n.onnx",{executionProviders:["wasm"],graphOptimizationLevel:"all"});
      return session;
    })().catch(e=>{loading=null;throw e;});
    return loading;
  }
  window.smartAssistSmokeMode=()=>window.__smartAssistSmoke===true;
  window.smartAssistTelemetry=value=>{
    if(window.smartAssistSmokeMode())window.__smartAssistTelemetry=JSON.parse(value);
  };
  window.smartAssistSetVoice=value=>{
    state.voiceEnabled=Boolean(value);
    state.voiceStatus=state.voiceEnabled?"On":"Off";
    if(!state.voiceEnabled&&state.voiceAvailable)speechSynthesis.cancel();
  };
  window.smartAssistEnable=()=>{
    if(enabled&&!state.error)return;
    enabled=true;const g=++generation;
    if(state.voiceEnabled)state.voiceStatus="On";
    Object.assign(state,{ready:false,error:false,status:"Loading YOLOv8-N...",detections:[]});
    say("Smart Assit starting. Experimental assistance only.",true);
    load().then(()=>{if(g===generation&&enabled)Object.assign(state,{ready:true,status:"AI ready · awaiting RGB frame"});})
      .catch(e=>{if(g===generation){Object.assign(state,{ready:false,error:true,status:"Model load failed: "+e.message});say("AI assistance unavailable.",true);enabled=false;}});
  };
  window.smartAssistDisable=()=>{
    enabled=false;++generation;
    if("speechSynthesis" in window)speechSynthesis.cancel();
    Object.assign(state,{ready:false,status:"AI stopped",detections:[],error:false});
  };
  window.smartAssistState=()=>JSON.stringify(state);
  async function preprocess(image){
    const width=image.naturalWidth,height=image.naturalHeight,side=320;
    if(!width||!height)throw Error("Empty RGB image");
    const scale=Math.min(side/width,side/height);
    const rw=Math.round(width*scale),rh=Math.round(height*scale);
    const padX=Math.floor((side-rw)/2),padY=Math.floor((side-rh)/2);
    const canvas=document.createElement("canvas");canvas.width=canvas.height=side;
    const ctx=canvas.getContext("2d",{willReadFrequently:true});
    ctx.fillStyle="rgb(114,114,114)";ctx.fillRect(0,0,side,side);
    ctx.drawImage(image,padX,padY,rw,rh);
    const pixels=ctx.getImageData(0,0,side,side).data, plane=side*side;
    const input=new Float32Array(3*plane);
    for(let i=0;i<plane;i++){input[i]=pixels[i*4]/255;input[plane+i]=pixels[i*4+1]/255;input[2*plane+i]=pixels[i*4+2]/255;}
    return {tensor:new ort.Tensor("float32",input,[1,3,side,side]),meta:{width,height,scale,padX,padY}};
  }
  window.smartAssistSubmit=async(png,seq)=>{
    if(!enabled||!state.ready||state.busy)return;
    const g=generation;state.busy=true;
    const begin=performance.now();
    try{
      const image=new Image();image.src="data:image/png;base64,"+png;await image.decode();
      const {tensor,meta}=await preprocess(image);
      const outputs=await session.run({[session.inputNames[0]]:tensor});
      const output=outputs[session.outputNames[0]];
      const detections=decode(output.data,output.dims,meta,.30);
      const latencyMs=Math.round(performance.now()-begin);
      if(g!==generation||!enabled)return;
      Object.assign(state,{seq,detections,frames:state.frames+1,latencyMs,status:"AI running"});
      if(detections.length){
        // Central objects first, then confidence; do not infer distance from box size.
        const d=[...detections].sort((a,b)=>Number(b.direction==="ahead")-Number(a.direction==="ahead")||b.score-a.score)[0];
        say(announce(d));
      }
    }catch(e){
      if(g===generation){Object.assign(state,{ready:false,error:true,status:"Inference failed: "+e.message,detections:[]});say("AI assistance unavailable.",true);enabled=false;}
    }finally{state.busy=false;}
  };
}
