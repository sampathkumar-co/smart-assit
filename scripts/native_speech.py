"""Latest-only native speech with visibility heartbeat and cancellable child process."""
import json
import fcntl
import tempfile
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

GAP_SECONDS = .55
EMERGENCY_GAP_SECONDS = .12
MAX_SPEECH_SECONDS = 12.0

def open_audio_lock():
    # Shared between native sessions. Never unlink a lock file while it is in use.
    path=Path(tempfile.gettempdir())/f"smart-assit-audio-{os.getuid()}.lock"
    return os.open(path,os.O_CREAT|os.O_RDWR|os.O_NOFOLLOW,0o600)

def try_lock(fd):
    try:
        fcntl.flock(fd,fcntl.LOCK_EX|fcntl.LOCK_NB)
        return True
    except BlockingIOError:
        return False

def read(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None

def publish(path, value):
    tmp=path.with_suffix(".tmp")
    tmp.write_text(json.dumps(value),encoding="utf-8")
    os.replace(tmp,path)

def stop_process(child):
    """Stop the whole owned process group; never start a successor before reaping."""
    if child is None:
        return True
    # The wrapper may already have exited while its audio subprocess is alive.
    try:
        os.killpg(child.pid,signal.SIGTERM)
    except ProcessLookupError:
        pass
    except OSError:
        return False
    try:
        child.wait(timeout=.35)
    except subprocess.TimeoutExpired:
        pass
    try:
        os.killpg(child.pid,signal.SIGKILL)
    except ProcessLookupError:
        pass
    except OSError:
        return False
    try:
        child.wait(timeout=.5)
    except subprocess.TimeoutExpired:
        return False
    return True

def valid(key, keys, age):
    return bool(key) and key in keys and age <= .55

def installed_voices():
    if sys.platform != "darwin":
        return {}
    try:
        lines=subprocess.check_output(["/usr/bin/say","-v","?"],text=True,timeout=5).splitlines()
        result={}
        for line in lines:
            match=re.match(r"^(.+?)\s+([a-z]{2}_[A-Z]{2})\s+#",line)
            if match:
                name,locale=match.groups()
                code=locale[:2]
                if code not in result or locale==code+"_IN":
                    result[code]=name.strip()
        return result
    except (OSError,subprocess.SubprocessError):
        return {}

def render_command(req, voices, output):
    """Generate an audio file; this process never plays sound."""
    code=req["language"]
    command=["/usr/bin/say","-o",str(output)]
    if code!="en":
        command+=["-r","320" if code=="te" else "235"]
    if code in voices:
        command+=["-v",voices[code]]
    return command+[req["text"]]

def command_for(req, voices):
    # On macOS the helper first synthesizes to a private file, then performs
    # synchronous playback with the one owned afplay process. No live 'say'
    # utterance is handed to the system speech server.
    return [sys.executable,str(Path(__file__).resolve()),"--play",
            json.dumps(req,ensure_ascii=False),json.dumps(voices)]

ROAD_WARNINGS={
    "en":{"cross_wait":"Wait. Do not cross the road.","cross_go":"Pedestrian phase. Cross at the zebra crossing.","ahead":"Caution! Car approaching ahead.","behind":"Caution! Car approaching from behind.","left":"Caution! Car approaching from the left.","right":"Caution! Car approaching from the right."},
    "te":{"cross_wait":"ఆగండి. రోడ్డు దాటవద్దు.","cross_go":"పాదచారుల సమయం. జీబ్రా క్రాసింగ్ దాటండి.","ahead":"జాగ్రత్త! ముందు కారు వస్తోంది.","behind":"జాగ్రత్త! వెనుక కారు వస్తోంది.","left":"జాగ్రత్త! ఎడమవైపు కారు వస్తోంది.","right":"జాగ్రత్త! కుడివైపు కారు వస్తోంది."},
    "hi":{"cross_wait":"रुकिए। सड़क पार न करें।","cross_go":"पैदल यात्री का समय। ज़ेब्रा क्रॉसिंग से पार करें।","ahead":"सावधान! आगे कार आ रही है।","behind":"सावधान! पीछे कार आ रही है।","left":"सावधान! बाईं ओर कार आ रही है।","right":"सावधान! दाईं ओर कार आ रही है।"},
}

# Independent cache keys for new directional and forward instructions.
DIRECTIONAL_CROSSING_WARNINGS={'en': {'cross_locate_ahead': 'Zebra crossing ahead. Stay on the footpath.', 'cross_locate_left': 'Zebra crossing on your left. Stay on the footpath.', 'cross_locate_right': 'Zebra crossing on your right. Stay on the footpath.', 'cross_locate_behind': 'Zebra crossing behind you. Stay on the footpath.', 'cross_align_left': 'Turn left toward the zebra crossing and wait.', 'cross_align_right': 'Turn right toward the zebra crossing and wait.', 'cross_align_behind': 'Turn around toward the zebra crossing and wait.', 'cross_forward': 'Pedestrian phase. Move forward across the zebra crossing.', 'cross_wait': 'Wait. Do not cross the road.'}, 'te': {'cross_locate_ahead': 'జీబ్రా క్రాసింగ్ ముందుంది. ఫుట్\u200cపాత్ మీద ఉండండి.', 'cross_locate_left': 'జీబ్రా క్రాసింగ్ ఎడమవైపు ఉంది. ఫుట్\u200cపాత్ మీద ఉండండి.', 'cross_locate_right': 'జీబ్రా క్రాసింగ్ కుడివైపు ఉంది. ఫుట్\u200cపాత్ మీద ఉండండి.', 'cross_locate_behind': 'జీబ్రా క్రాసింగ్ వెనుక ఉంది. ఫుట్\u200cపాత్ మీద ఉండండి.', 'cross_align_left': 'జీబ్రా క్రాసింగ్ వైపు ఎడమకు తిరిగి ఆగండి.', 'cross_align_right': 'జీబ్రా క్రాసింగ్ వైపు కుడికి తిరిగి ఆగండి.', 'cross_align_behind': 'జీబ్రా క్రాసింగ్ వైపు వెనక్కి తిరిగి ఆగండి.', 'cross_forward': 'పాదచారుల సమయం. జీబ్రా క్రాసింగ్ మీద ముందుకు నడవండి.', 'cross_wait': 'ఆగండి. రోడ్డు దాటవద్దు.'}, 'hi': {'cross_locate_ahead': 'ज़ेब्रा क्रॉसिंग आगे है। फुटपाथ पर रहें।', 'cross_locate_left': 'ज़ेब्रा क्रॉसिंग बाईं ओर है। फुटपाथ पर रहें।', 'cross_locate_right': 'ज़ेब्रा क्रॉसिंग दाईं ओर है। फुटपाथ पर रहें।', 'cross_locate_behind': 'ज़ेब्रा क्रॉसिंग पीछे है। फुटपाथ पर रहें।', 'cross_align_left': 'ज़ेब्रा क्रॉसिंग की ओर बाईं तरफ मुड़ें और रुकें।', 'cross_align_right': 'ज़ेब्रा क्रॉसिंग की ओर दाईं तरफ मुड़ें और रुकें।', 'cross_align_behind': 'ज़ेब्रा क्रॉसिंग की ओर पीछे मुड़ें और रुकें।', 'cross_forward': 'पैदल यात्री का समय। ज़ेब्रा क्रॉसिंग पर आगे बढ़ें।', 'cross_wait': 'रुकिए। सड़क पार न करें।'}}
for language,phrases in DIRECTIONAL_CROSSING_WARNINGS.items():
    ROAD_WARNINGS[language]={"cross_forward":phrases["cross_forward"],**ROAD_WARNINGS[language],**phrases}

def warm_road_cache(folder, voices, code, stop_event):
    # Silent generation, outside the audio owner and detector loop.
    if code not in ROAD_WARNINGS:
        return
    for direction,text in ROAD_WARNINGS[code].items():
        if stop_event.is_set() or (folder/"stop").exists():
            return
        native=sys.platform=="darwin" and (code in voices or code=="en")
        suffix=".aiff" if native else ".mp3"
        output=folder/f"road-{code}-{direction}{suffix}"
        if output.is_file() and output.stat().st_size>0:
            continue
        temporary=folder/f"road-{code}-{direction}.{os.getpid()}-{time.time_ns()}.tmp{suffix}"
        try:
            if native:
                subprocess.run(render_command({"language":code,"text":text},voices,temporary),check=True,timeout=9)
            else:
                from gtts import gTTS
                gTTS(text,lang=code,timeout=4).save(str(temporary))
            if temporary.stat().st_size>0 and not stop_event.is_set():
                os.replace(temporary,output)
        except Exception:
            pass
        finally:
            temporary.unlink(missing_ok=True)

def cached_road_request(folder, req):
    code=req.get("language")
    direction=req.get("cache_direction")
    if ROAD_WARNINGS.get(code,{}).get(direction)!=req.get("text") or not direction:
        return req
    for suffix in (".aiff",".mp3"):
        path=folder/f"road-{code}-{direction}{suffix}"
        if path.is_file() and path.stat().st_size>0:
            return {**req,"cached_audio":str(path)}
    return req

def play_request(req, voices):
    code=req["language"]
    def expired():
        return time.time()>=float(req.get("expires_at",float("inf")))
    if expired():
        return 1
    with tempfile.TemporaryDirectory(prefix="smart-assit-voice-") as folder:
        inherited=tuple(int(v) for v in os.environ.get("SMART_ASSIT_AUDIO_FD","").split(",") if v.isdigit())
        if req.get("cached_audio"):
            playback=["/usr/bin/afplay"]
            if code=="te" and req["cached_audio"].endswith(".mp3"):
                playback+=["-r","1.15"]
            subprocess.run(playback+[req["cached_audio"]],check=True,timeout=5,pass_fds=inherited)
            return 0
        audio=Path(folder)/"speech.aiff"
        if sys.platform=="darwin" and (code in voices or code=="en"):
            subprocess.run(render_command(req,voices,audio),check=True,timeout=9)
        else:
            from gtts import gTTS
            audio=Path(folder)/"speech.mp3"
            gTTS(req["text"],lang=code,timeout=8).save(str(audio))
        if expired():
            return 1
        playback=["/usr/bin/afplay"]
        if code=="te" and audio.suffix==".mp3":
            playback+=["-r","1.15"]
        subprocess.run(playback+[str(audio)],check=True,timeout=12,pass_fds=inherited)
    return 0

def supervise(folder, stop_event, language=None):
    import threading
    voices=installed_voices()
    cache_dir=folder
    if language in ROAD_WARNINGS:
        try:
            cache_dir=folder.parent/"road-voice-cache-v2"
            cache_dir.mkdir(parents=True,exist_ok=True)
        except OSError:
            cache_dir=folder
        threading.Thread(target=warm_road_cache,args=(cache_dir,voices,language,stop_event),daemon=True).start()
    state=folder/"speech-state.json"
    child=None
    active_id=-1
    active_key=""
    last_id=-1
    last_tick=None
    heartbeat_at=-1000.0
    keys=[]
    child_started=0.0
    quiet_until=0.0
    last_stopped_at=-1000.0
    pending=None
    fd=open_audio_lock()
    locked=False
    try:
        while not stop_event.is_set() and not (folder/"stop").exists():
            now=time.monotonic()
            heartbeat=read(folder/"speech-valid.json")
            if heartbeat and heartbeat.get("tick")!=last_tick:
                last_tick=heartbeat.get("tick")
                heartbeat_at=now
                keys=heartbeat.get("keys",[])
            req=read(folder/"speech.json")
            if req and req.get("id")!=last_id:
                last_id=req["id"]
                pending=req
            if child is not None:
                finished=child.poll() is not None
                cancelled=(active_key not in keys or now-heartbeat_at>2.0 or
                           now-child_started>MAX_SPEECH_SECONDS or
                           (pending is not None and pending["id"]!=active_id))
                if finished or cancelled:
                    outcome=("done" if child.returncode==0 else "failed") if finished and not cancelled else "cancelled"
                    if not stop_process(child):
                        # Fail closed: retain ownership and retry termination, not playback.
                        time.sleep(.05)
                        continue
                    child=None
                    emergency_cancel=bool(pending and pending.get("urgent") and not pending.get("text"))
                    last_stopped_at=time.monotonic()
                    quiet_until=last_stopped_at+(EMERGENCY_GAP_SECONDS if emergency_cancel else GAP_SECONDS)
                    publish(state,{"id":active_id,"busy":False,"result":outcome})
            now=time.monotonic()
            # An urgent request may arrive just after a normal cancellation or
            # completion. Shorten only the post-termination silence, never
            # playback or the process ownership/termination checks.
            if child is None and pending and pending.get("urgent"):
                quiet_until=min(quiet_until,last_stopped_at+EMERGENCY_GAP_SECONDS)
            if child is None and locked and now>=quiet_until:
                fcntl.flock(fd,fcntl.LOCK_UN)
                locked=False
            if child is None and pending is not None:
                active_id=pending["id"]
                active_key=pending.get("key","")
                if not pending.get("text") or not valid(active_key,keys,now-heartbeat_at):
                    publish(state,{"id":active_id,"busy":False,"result":"cancelled"})
                    pending=None
                elif now>=quiet_until and (locked or try_lock(fd)):
                    locked=True
                    # Inherit the lock into direct playback so a crashed supervisor
                    # cannot immediately permit another session to start audio.
                    try:
                        child=subprocess.Popen(command_for(cached_road_request(cache_dir,pending),voices),start_new_session=True,
                                               pass_fds=(fd,),env={**os.environ,"SMART_ASSIT_AUDIO_FD":str(fd)},stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                        child_started=time.monotonic()
                        publish(state,{"id":active_id,"busy":True,"result":"playing"})
                    except OSError:
                        quiet_until=time.monotonic()+GAP_SECONDS
                        publish(state,{"id":active_id,"busy":False,"result":"failed"})
                    pending=None
                else:
                    publish(state,{"id":active_id,"busy":True,"result":"waiting"})
            time.sleep(.025)
    finally:
        if child is not None:
            stop_process(child)
        if locked:
            time.sleep(GAP_SECONDS)
        os.close(fd)

if __name__=="__main__" and len(sys.argv)==4 and sys.argv[1]=="--play":
    raise SystemExit(play_request(json.loads(sys.argv[2]),json.loads(sys.argv[3])))


