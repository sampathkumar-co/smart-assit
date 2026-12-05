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

const LANGUAGES = {
  en: {locale:"en-IN", confirmed:"English is selected.", starting:"Smart Assit starting. Experimental assistance only.", unavailable:"AI assistance unavailable."},
  te: {locale:"te-IN", confirmed:"తెలుగు భాష ఎంపిక చేయబడింది.", starting:"స్మార్ట్ అసిస్ట్ ప్రారంభమవుతోంది. ఇది ప్రయోగాత్మక సహాయం మాత్రమే.", unavailable:"AI సహాయం ప్రస్తుతం అందుబాటులో లేదు."},
  hi: {locale:"hi-IN", confirmed:"हिंदी भाषा चुनी गई है।", starting:"स्मार्ट असिस्ट शुरू हो रहा है। यह केवल प्रयोगात्मक सहायता है।", unavailable:"एआई सहायता उपलब्ध नहीं है।"}
};
const LOCAL_LABELS={
 te:{"person":"వ్యక్తి","bicycle":"సైకిల్","car":"కారు","motorcycle":"మోటార్ సైకిల్","bus":"బస్సు","truck":"ట్రక్కు","train":"రైలు","traffic light":"ట్రాఫిక్ లైట్","stop sign":"స్టాప్ గుర్తు","bench":"బెంచ్","chair":"కుర్చీ","couch":"సోఫా","dining table":"బల్ల","potted plant":"కుండీలో మొక్క","dog":"కుక్క","cat":"పిల్లి","backpack":"బ్యాగ్","bottle":"సీసా","book":"పుస్తకం","cell phone":"ఫోన్","laptop":"ల్యాప్‌టాప్","umbrella":"గొడుగు"},
 hi:{"person":"व्यक्ति","bicycle":"साइकिल","car":"कार","motorcycle":"मोटरसाइकिल","bus":"बस","truck":"ट्रक","train":"रेलगाड़ी","traffic light":"ट्रैफिक लाइट","stop sign":"रुकने का संकेत","bench":"बेंच","chair":"कुर्सी","couch":"सोफ़ा","dining table":"मेज़","potted plant":"गमले का पौधा","dog":"कुत्ता","cat":"बिल्ली","backpack":"बैग","bottle":"बोतल","book":"किताब","cell phone":"फ़ोन","laptop":"लैपटॉप","umbrella":"छाता"}
};
function parseLanguage(input){
  const words=String(input||"").toLowerCase().trim();
  const matches=[];
  if(/\b(english|inglish)\b|ఇంగ్లీష్|अंग्रेज़ी|अंग्रेजी/.test(words))matches.push("en");
  if(/\b(telugu|telgu|telegu)\b|తెలుగు|तेलुगु/.test(words))matches.push("te");
  if(/\b(hindi|hindee)\b|हिंदी|हिन्दी|హిందీ/.test(words))matches.push("hi");
  return matches.length===1?matches[0]:null;
}
function announceName(d,lang="en"){
  if(lang==="te"){
    const label=LOCAL_LABELS.te[d.label]||"వస్తువు";
    const where=({ahead:"ముందు",left:"ఎడమ వైపు",right:"కుడి వైపు"})[d.direction]||"సమీపంలో";
    return "మీ "+where+" "+label+" గుర్తించబడింది.";
  }
  if(lang==="hi"){
    const label=LOCAL_LABELS.hi[d.label]||"वस्तु";
    const where=({ahead:"सामने",left:"बाईं ओर",right:"दाईं ओर"})[d.direction]||"पास";
    return "आपके "+where+" "+label+" का पता चला है।";
  }
  return d.label + (d.direction==="ahead"?" detected ahead.":" detected on your "+d.direction+".");
}

function announce(d,lang="en"){
 const name=announceName(d,lang);
 if(!Number.isFinite(d.distance_m)||d.distance_m<=0)return name;
 const n=(d.distance_m>=1?Math.round(d.distance_m*2)/2:d.distance_m).toFixed(1);
 return name+(lang==="te"?" సుమారు "+n+" మీటర్ల దూరంలో ఉంది.":lang==="hi"?" लगभग "+n+" मीटर की दूरी पर है।":" About "+n+" meters away.");
}
function prioritize(detections){
 return [...detections].sort((a,b)=>(Number.isFinite(a.distance_m)?a.distance_m:Infinity)-(Number.isFinite(b.distance_m)?b.distance_m:Infinity)||
   Number(b.direction==="ahead")-Number(a.direction==="ahead")||b.score-a.score);
}

const TALK={
 en:{unknown:"Ask what is ahead, left or right, how many objects, or ask to change language or environment.",stale:"I do not have a recent camera result. Please wait for a new detection.",empty:"No matching object was detected. This does not mean the path is clear.",navigation:"Safe navigation and crossing guidance are not available yet.",muted:"Automatic announcements are paused. You can still ask questions.",resumed:"Automatic announcements are enabled.",scene:"Switching environment.",greet:"Hello. I am Smart Assit.",thanks:"You are welcome."},
 te:{unknown:"ముందు, ఎడమ లేదా కుడి వైపు ఏముందో, వస్తువుల సంఖ్య లేదా భాష మార్చమని అడగండి.",stale:"తాజా కెమెరా సమాచారం లేదు. కొత్త గుర్తింపు కోసం వేచి ఉండండి.",empty:"వస్తువు గుర్తించబడలేదు. దారి సురక్షితమని దీని అర్థం కాదు.",navigation:"సురక్షిత మార్గ సూచనలు ఇంకా అందుబాటులో లేవు.",muted:"స్వయంచాలక ప్రకటనలు ఆపబడ్డాయి. మీరు ప్రశ్నలు అడగవచ్చు.",resumed:"స్వయంచాలక ప్రకటనలు ప్రారంభమయ్యాయి.",scene:"పరిసరాలు మార్చుతున్నాను.",greet:"నమస్కారం. నేను స్మార్ట్ అసిస్ట్.",thanks:"స్వాగతం."},
 hi:{unknown:"सामने, बाईं या दाईं ओर की वस्तुओं, उनकी संख्या, भाषा या वातावरण बदलने के बारे में पूछें।",stale:"हाल का कैमरा परिणाम उपलब्ध नहीं है। नई पहचान की प्रतीक्षा करें।",empty:"कोई मेल खाती वस्तु नहीं पहचानी गई। इसका अर्थ यह नहीं है कि रास्ता सुरक्षित है।",navigation:"सुरक्षित मार्गदर्शन अभी उपलब्ध नहीं है।",muted:"स्वचालित घोषणाएँ रोक दी गई हैं। आप प्रश्न पूछ सकते हैं।",resumed:"स्वचालित घोषणाएँ चालू हैं।",scene:"वातावरण बदल रहा हूँ।",greet:"नमस्ते। मैं स्मार्ट असिस्ट हूँ।",thanks:"आपका स्वागत है।"}
};
function intentFor(text){
 const t=String(text||"").toLowerCase().trim();
 const lang=parseLanguage(t);
 if(lang&&(/change|switch|select|speak|language|భాష|మార్చ|మాట్లాడు|भाषा|बदल|बोल|चुन/.test(t)||/^(telugu|english|hindi|తెలుగు|ఇంగ్లీష్|హిందీ|हिंदी|हिन्दी|अंग्रेजी|अंग्रेज़ी|तेलुगु)[.!। ]*$/.test(t)))return {type:"language",lang};
 const scenes=[["corridor",/corridor|hallway|కారిడార్|వరండా|गलियारा|कॉरिडोर/],["classroom",/classroom|class room|తరగతి|క్లాస్.?రూమ్|कक्षा|क्लासरूम/],["road",/road|street|రోడ్డు|రహదారి|सड़क|रोड/],["park",/park|garden|courtyard|పార్క్|తోట|पार्क|बगीचा/]];
 if(/switch|change|open|go to|environment|scene|మార్చ|వెళ్ళు|వెళ్ల|తెరువు|बदल|खोल|जाओ|चलो/.test(t)||/^(corridor|classroom|road|park|కారిడార్|రోడ్డు|పార్క్|कक्षा|सड़क|पार्क)[.!। ]*$/.test(t)){const s=scenes.find(([,p])=>p.test(t));if(s)return {type:"scene",scene:s[0]};}
 if(/resume|enable announcements|start speaking|మళ్ళీ మాట్లాడు|ప్రకటనలు ప్రారంభ|बोलना शुरू|घोषणा चालू/.test(t))return {type:"resume"};
 if(/stop speaking|stop announcements|mute|quiet|మాట్లాడటం ఆపు|మాట్లాడకు|ప్రకటనలు ఆపు|बोलना बंद|चुप|घोषणा बंद/.test(t))return {type:"mute"};
 if(/safe|guide|navigate|cross|సురక్షిత|దారి|मार्ग|सुरक्षित|रास्ता/.test(t))return {type:"navigation"};
 const distance=/distance|how far|దూరం|దూరంలో|दूरी|कितनी दूर|कितना दूर/.test(t);
 if(/thank|ధన్యవాద|शुक्रिया|धन्यवाद/.test(t))return {type:"thanks"};
 if(/^(hello|hi|hey|నమస్కారం|నమస్తే|नमस्ते|नमस्कार)[.!। ]*$/.test(t))return {type:"greet"};
 let direction=null;
 if(/\bleft\b|ఎడమ|बाईं|बाएं|बाएँ|बायें|बायां/.test(t))direction="left";
 else if(/\bright\b|కుడి|दाईं|दाएं|दाएँ|दायें|दायां/.test(t))direction="right";
 else if(/ahead|front|ముందు|सामने|आगे/.test(t))direction="ahead";
 const count=/how many|count|ఎన్ని|ఎంత మంది|సంఖ్య|कितने|कितनी|गिन/.test(t);
 if(direction||count||distance||/what|see|detect|describe|around|ఎవరు|ఏమి|ఏముంది|ఏం|వస్తువు|కనిప|क्या|कौन|दिख|बताओ|आसपास/.test(t)){
  let object=null;
  for(const name of LABELS){if(new RegExp("\\b"+name+"(?:s|es)?\\b","i").test(t)||[LOCAL_LABELS.te[name],LOCAL_LABELS.hi[name]].filter(Boolean).some(v=>t.includes(v))){object=name;break;}}
  if(!object&&/\b(people|persons)\b|మంది|लोग/.test(t))object="person";
  return {type:distance?"distance":count?"count":"describe",direction,object,follow:/\b(them|those|it|there)\b|వాటి|అక్కడ|वहाँ|वहां|उन/.test(t)};
 }
 return {type:"unknown"};
}
function describeScene(detections,intent,lang){
 const p=TALK[lang];const d=detections.filter(x=>(!intent.direction||x.direction===intent.direction)&&(!intent.object||x.label===intent.object));
 if(intent.type==="count"){
  if(lang==="te")return "గుర్తించిన సంఖ్య "+d.length+". ఇది కెమెరాలో గుర్తించిన వస్తువుల సంఖ్య మాత్రమే.";
  if(lang==="hi")return "पहचानी गई संख्या "+d.length+" है। यह केवल कैमरे में पहचानी गई वस्तुओं की संख्या है।";
  return d.length+" matching detections in the latest camera frame.";
 }
 if(!d.length)return p.empty;
 if(intent.type==="distance"){
  const ranged=d.filter(x=>Number.isFinite(x.distance_m)&&x.distance_m>0);
  if(!ranged.length)return lang==="te"?"దూరం అంచనా అందుబాటులో లేదు.":lang==="hi"?"दूरी का अनुमान उपलब्ध नहीं है।":"Distance estimate unavailable.";
  return [...new Set(prioritize(ranged).map(x=>announce(x,lang)))].slice(0,3).join(" ");
 }
 return [...new Set(prioritize(d).map(x=>announce(x,lang)))].slice(0,4).join(" ");
}

if(typeof module!=="undefined") module.exports={decode,direction,iou,announce,LABELS,parseLanguage,LANGUAGES,intentFor,describeScene,prioritize};
if(typeof window!=="undefined"){
  const state={status:"AI not started",ready:false,busy:false,error:false,seq:-1,detections:[],frames:0,latencyMs:null,voiceEnabled:true,voiceAvailable:"speechSynthesis" in window,voiceStatus:"On"};
  let session=null,loading=null,enabled=false,generation=0,lastVoice=-Infinity;
  const spokenAt=new Map();

  let selectedLanguage="en", recognition=null;
  const languageState={selected:"",message:"Select your language.",listening:false};
  function setVoiceLanguage(u,code){
    u.lang=LANGUAGES[code].locale;
    const voices=speechSynthesis.getVoices?.()||[];
    const voice=voices.find(v=>v.lang.toLowerCase()===u.lang.toLowerCase())||voices.find(v=>v.lang.toLowerCase().split("-")[0]===code);
    if(voice)u.voice=voice;
  }
  function speakSelection(message,code){
    if(!("speechSynthesis" in window)){languageState.message+=" (Speech output unavailable.)";return;}
    const u=new SpeechSynthesisUtterance(message);
    setVoiceLanguage(u,code);
    speaking=true;
    const finish=()=>{speaking=false;if(speechTimer!==null){clearTimeout(speechTimer);speechTimer=null;}scheduleCommandMic();};
    u.onend=finish;
    u.onerror=e=>{if(!["canceled","interrupted"].includes(e.error))languageState.message=message+" (Speech output unavailable.)";finish();};
    speechSynthesis.cancel();
    if(typeof setTimeout==="function")speechTimer=setTimeout(finish,15000);
    speechSynthesis.speak(u);
  }
  window.smartAssistLanguageState=()=>JSON.stringify(languageState);
  window.smartAssistPromptLanguage=()=>{
    speakSelection("Please select your language. Telugu, English, or Hindi.","en");
  };
  window.smartAssistSelectLanguage=code=>{
    if(!Object.prototype.hasOwnProperty.call(LANGUAGES,code))return false;
    selectedLanguage=code;
    languageState.selected=code;languageState.message=LANGUAGES[code].confirmed;languageState.listening=false;
    if(recognition){const old=recognition;recognition=null;try{old.abort();}catch(_){}}
    if(retryTimer!==null)clearTimeout(retryTimer);
    speakSelection(LANGUAGES[code].confirmed,code);
    return true;
  };
  let selectionStarted=false, retryTimer=null, attempts=0, activationNeeded=false;
  const selectionPrompt="Please say your preferred language. Telugu, English, or Hindi.";
  function retryLanguage(){
    if(languageState.selected||activationNeeded)return;
    if(++attempts>=5){languageState.message="Language not recognized. Reload the page and speak again.";return;}
    retryTimer=setTimeout(()=>promptAndListen("Language not recognized. Please say Telugu, English, or Hindi."),650);
  }
  function requireActivation(message){
    activationNeeded=true;
    languageState.listening=false;
    languageState.message=message+" Press any key or tap once to enable microphone and audio, then speak your language.";
  }
  function promptAndListen(text){
    if(languageState.selected)return;
    languageState.message=text;
    if(!("speechSynthesis" in window)){window.smartAssistListenLanguage();return;}
    const u=new SpeechSynthesisUtterance(text);
    setVoiceLanguage(u,"en");
    let completed=false;
    let watchdog=null;
    const finish=()=>{if(completed)return;completed=true;clearTimeout(watchdog);window.smartAssistListenLanguage();};
    u.onend=finish;
    u.onerror=e=>{if(completed)return;completed=true;clearTimeout(watchdog);if(e.error==="not-allowed")requireActivation("Browser audio needs permission.");else window.smartAssistListenLanguage();};
    speechSynthesis.cancel();
    watchdog=setTimeout(()=>{if(completed)return;completed=true;speechSynthesis.cancel();window.smartAssistListenLanguage();},12000);
    speechSynthesis.speak(u);
  }
  window.smartAssistBeginLanguageSelection=()=>{
    if(selectionStarted)return;
    selectionStarted=true;
    const activate=()=>{
      if(!activationNeeded)return;
      activationNeeded=false;attempts=0;if(languageState.selected){scheduleCommandMic();return;}promptAndListen(selectionPrompt);
    };
    window.addEventListener?.("pointerdown",activate);
    window.addEventListener?.("keydown",activate);
    promptAndListen(selectionPrompt);
  };
  window.smartAssistListenLanguage=()=>{
    const Recognition=window.SpeechRecognition||window.webkitSpeechRecognition;
    if(!Recognition){languageState.message="Voice recognition unavailable. Open this application in a supported Chrome browser.";return;}
    if(recognition||languageState.selected)return;
    const r=new Recognition();recognition=r;r.lang="en-IN";r.continuous=false;r.interimResults=false;r.maxAlternatives=3;
    languageState.listening=true;languageState.message="Listening now. Say Telugu, English, or Hindi.";
    r.onresult=e=>{
      if(recognition!==r)return;
      const candidates=Array.from(e.results[e.resultIndex]||[]);
      const code=candidates.map(c=>parseLanguage(c.transcript)).find(Boolean);
      if(code)window.smartAssistSelectLanguage(code);
      else languageState.message="Language not recognized.";
    };
    r.onerror=e=>{
      if(recognition!==r)return;
      languageState.listening=false;
      if(e.error==="not-allowed"||e.error==="service-not-allowed")requireActivation("Microphone access is required. Allow it in Chrome settings.");
      else if(e.error==="audio-capture"||e.error==="network"){activationNeeded=true;languageState.message="Microphone or network unavailable. Check the connection and reload.";}
    };
    r.onend=()=>{if(recognition!==r)return;recognition=null;languageState.listening=false;retryLanguage();};
    try{r.start();}catch(_){recognition=null;requireActivation("Could not start microphone.");}
  };


  let assistantOn=false,commandRecognition=null,commandTimer=null,speechTimer=null,speaking=false,userSpeaking=false,autoAnnouncements=true,lastFrameAt=null,viewCurrent=false,sceneEpoch=0,actionId=0,lastIntent=null,lastCommandMicAt=-Infinity;
  const assistant={listening:false,transcript:"",reply:"",language:"en",status:"inactive",action:null};
  window.smartAssistConversationState=()=>JSON.stringify(assistant);
  window.smartAssistToggleFullscreen=()=>{
    if(typeof document==="undefined")return;
    try{
      const result=document.fullscreenElement?document.exitFullscreen():document.documentElement.requestFullscreen();
      result?.catch(()=>{assistant.status="Full screen requires a browser gesture; use the browser full-screen shortcut.";});
    }catch(_){assistant.status="Browser full screen unavailable";}
  };
  window.smartAssistConsumeAction=id=>{if(assistant.action?.id===id)assistant.action=null;};
  window.smartAssistSetViewCurrent=(value,seq)=>{viewCurrent=Boolean(value)&&seq===state.seq;};
  window.smartAssistSceneChanged=()=>{sceneEpoch++;viewCurrent=false;lastFrameAt=null;lastIntent=null;state.detections=[];state.seq=-1;spokenAt.clear();};
  function stopCommandMic(){
    if(commandTimer!==null){clearTimeout(commandTimer);commandTimer=null;}
    if(commandRecognition){const r=commandRecognition;commandRecognition=null;try{r.abort();}catch(_){}}
    assistant.listening=false;userSpeaking=false;
  }
  function scheduleCommandMic(delay=350){
    if(!assistantOn||speaking||activationNeeded||commandTimer!==null)return;
    commandTimer=setTimeout(()=>{commandTimer=null;startCommandMic();},delay);
  }
  function assistantSpeak(message){
    assistant.reply=message;assistant.language=selectedLanguage;
    if(!state.voiceAvailable){assistant.status="Speech output unavailable";scheduleCommandMic();return;}
    stopCommandMic();speaking=true;
    if(speechTimer!==null)clearTimeout(speechTimer);
    const u=new SpeechSynthesisUtterance(message);setVoiceLanguage(u,selectedLanguage);
    let finished=false;
    const finish=()=>{if(finished)return;finished=true;if(speechTimer!==null){clearTimeout(speechTimer);speechTimer=null;}speaking=false;scheduleCommandMic();};
    u.onend=finish;u.onerror=e=>{assistant.status=e.error==="not-allowed"?"Audio permission required":"Speech output unavailable";finish();};
    speechSynthesis.cancel();speechTimer=setTimeout(()=>{finish();speechSynthesis.cancel();},20000);speechSynthesis.speak(u);
  }
  function handleCommand(text){
    assistant.transcript=String(text);const intent=intentFor(text);const p=TALK[selectedLanguage];
    if(intent.type==="language"){
      selectedLanguage=intent.lang;languageState.selected=intent.lang;languageState.message=LANGUAGES[intent.lang].confirmed;
      assistant.language=intent.lang;lastIntent=null;spokenAt.clear();assistantSpeak(LANGUAGES[intent.lang].confirmed);return;
    }
    if(intent.type==="scene"){assistant.action={id:++actionId,scene:intent.scene};assistantSpeak(p.scene);return;}
    if(intent.type==="mute"){autoAnnouncements=false;assistantSpeak(p.muted);return;}
    if(intent.type==="resume"){autoAnnouncements=true;assistantSpeak(p.resumed);return;}
    if(intent.type==="describe"||intent.type==="count"||intent.type==="distance"){
      if(intent.follow&&lastIntent){intent.direction=intent.direction||lastIntent.direction;intent.object=intent.object||lastIntent.object;}
      lastIntent=intent;
      assistantSpeak(!enabled||!state.ready||!viewCurrent||lastFrameAt===null||Date.now()-lastFrameAt>5000?p.stale:describeScene(state.detections,intent,selectedLanguage));return;
    }
    assistantSpeak(p[intent.type]||p.unknown);
  }
  function startCommandMic(){
    if(!assistantOn||speaking||activationNeeded||commandRecognition)return;
    const Recognition=window.SpeechRecognition||window.webkitSpeechRecognition;
    if(!Recognition){assistant.status="Voice recognition unavailable";return;}
    const r=new Recognition();commandRecognition=r;r.lang=LANGUAGES[selectedLanguage].locale;r.continuous=false;r.interimResults=false;r.maxAlternatives=1;
    assistant.status="Listening";assistant.listening=true;lastCommandMicAt=Date.now();
    r.onspeechstart=()=>{if(commandRecognition===r)userSpeaking=true;};
    r.onresult=e=>{if(commandRecognition!==r)return;const text=e.results[e.resultIndex]?.[0]?.transcript;if(text)handleCommand(text);};
    r.onerror=e=>{if(commandRecognition!==r)return;assistant.status=e.error;if(["not-allowed","service-not-allowed","audio-capture","network"].includes(e.error))activationNeeded=true;};
    r.onend=()=>{if(commandRecognition!==r)return;commandRecognition=null;assistant.listening=false;userSpeaking=false;scheduleCommandMic(500);};
    try{r.start();}catch(_){commandRecognition=null;assistant.listening=false;activationNeeded=true;assistant.status="Microphone unavailable";}
  }
  window.smartAssistStartConversation=()=>{
    if(assistantOn||!languageState.selected)return;
    assistantOn=true;assistant.language=selectedLanguage;assistant.status="Starting microphone";
    if(!speaking)scheduleCommandMic(700);
  };
  window.smartAssistStopConversation=()=>{assistantOn=false;stopCommandMic();if(speechTimer!==null)clearTimeout(speechTimer);speechTimer=null;speaking=false;assistant.status="inactive";if(state.voiceAvailable)speechSynthesis.cancel();};

  function say(message,force=false){
    if(!enabled||!state.voiceEnabled||!state.voiceAvailable)return;
    if(assistantOn&&((!autoAnnouncements&&!force)||speaking||userSpeaking||(!force&&Date.now()-lastCommandMicAt<2500)))return;
    const now=Date.now();
    if(!force&&(now-lastVoice<3500||(now-(spokenAt.get(message)??-Infinity)<10000)))return;
    lastVoice=now;spokenAt.set(message,now);
    const u=new SpeechSynthesisUtterance(message);
    setVoiceLanguage(u,selectedLanguage);u.rate=1;
    const voiceGeneration=generation;
    u.onstart=()=>{if(state.voiceEnabled&&generation===voiceGeneration)state.voiceStatus="On";};
    u.onerror=event=>{
      if(state.voiceEnabled&&generation===voiceGeneration&&!["interrupted","canceled"].includes(event.error)){
        state.voiceStatus=event.error==="not-allowed"?"Click Start to enable speech":"Speech output unavailable";
      }
    };
    if(assistantOn){assistantSpeak(message);return;}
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
  window.smartAssistSmokeSceneRequest=()=>{if(!window.smartAssistSmokeMode())return '';const scene=window.__smartAssistRequestedScene||'';window.__smartAssistRequestedScene='';return scene;};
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
    if(!assistantOn) say(LANGUAGES[selectedLanguage].starting,true);
    load().then(()=>{if(g===generation&&enabled)Object.assign(state,{ready:true,status:"AI ready · awaiting RGB frame"});})
      .catch(e=>{if(g===generation){Object.assign(state,{ready:false,error:true,status:"Model load failed: "+e.message});say(LANGUAGES[selectedLanguage].unavailable,true);enabled=false;}});
  };
  window.smartAssistDisable=()=>{
    enabled=false;++generation;
    if(!assistantOn&&"speechSynthesis" in window)speechSynthesis.cancel();
    lastFrameAt=null;viewCurrent=false;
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
  window.smartAssistAcceptDepth=(seq,json,fresh)=>{
    if(!enabled||state.seq!==seq||state.depthAccepted)return false;
    let enriched;try{enriched=JSON.parse(json);}catch(_){return false;}
    if(!Array.isArray(enriched)||enriched.length!==state.detections.length)return false;
    state.detections=enriched;state.depthAccepted=true;
    if(fresh&&enriched.length)say(announce(prioritize(enriched)[0],selectedLanguage));
    return true;
  };
  window.smartAssistSubmit=async(png,seq,deferSpeech=false)=>{
    if(!enabled||!state.ready||state.busy)return;
    const g=generation,epoch=sceneEpoch;state.busy=true;
    const begin=performance.now();
    try{
      const image=new Image();image.src="data:image/png;base64,"+png;await image.decode();
      const {tensor,meta}=await preprocess(image);
      const outputs=await session.run({[session.inputNames[0]]:tensor});
      const output=outputs[session.outputNames[0]];
      const detections=decode(output.data,output.dims,meta,.30);
      const latencyMs=Math.round(performance.now()-begin);
      if(g!==generation||epoch!==sceneEpoch||!enabled)return;
      lastFrameAt=Date.now();viewCurrent=false;
      Object.assign(state,{seq,detections,depthAccepted:!deferSpeech,frames:state.frames+1,latencyMs,status:"AI running"});
      if(!deferSpeech&&detections.length){
        // Central objects first, then confidence; do not infer distance from box size.
        const d=prioritize(detections)[0];
        say(announce(d,selectedLanguage));
      }
    }catch(e){
      if(g===generation&&epoch===sceneEpoch){Object.assign(state,{ready:false,error:true,status:"Inference failed: "+e.message,detections:[]});say(LANGUAGES[selectedLanguage].unavailable,true);enabled=false;}
    }finally{state.busy=false;}
  };
}
