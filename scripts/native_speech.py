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

def write_emergency_tone(path):
    # Locally generated short audible warning; does not require network TTS.
    import math, struct, wave
    sr=22050
    frames=[]
    for i in range(round(.20*sr)):
        t=i/sr
        envelope=min(1.,t/.015,max(0.,(.20-t)/.02))
        freq=880 if t<.10 else 660
        frames.append(struct.pack("<h",int(13000*envelope*math.sin(2*math.pi*freq*t))))
    with wave.open(str(path),"wb") as wav:
        wav.setparams((1,2,sr,0,"NONE","not compressed"))
        wav.writeframes(b"".join(frames))

ROAD_WARNINGS={
    "en":{"ahead":"Caution! Car ahead.","behind":"Caution! Car behind.","left":"Caution! Car left.","right":"Caution! Car right."},
    "te":{"ahead":"జాగ్రత్త! ముందు కారు.","behind":"జాగ్రత్త! వెనుక కారు.","left":"జాగ్రత్త! ఎడమవైపు కారు.","right":"జాగ్రత్త! కుడివైపు కారు."},
    "hi":{"ahead":"सावधान! आगे कार।","behind":"सावधान! पीछे कार।","left":"सावधान! बाईं ओर कार।","right":"सावधान! दाईं ओर कार।"},
}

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
        temporary=folder/f"road-{code}-{direction}.tmp{suffix}"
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
    with tempfile.TemporaryDirectory(prefix="smart-assit-voice-") as folder:
        inherited=tuple(int(v) for v in os.environ.get("SMART_ASSIT_AUDIO_FD","").split(",") if v.isdigit())
        if req.get("cached_audio"):
            playback=["/usr/bin/afplay"]
            if code=="te" and req["cached_audio"].endswith(".mp3"):
                playback+=["-r","1.15"]
            subprocess.run(playback+[req["cached_audio"]],check=True,timeout=5,pass_fds=inherited)
            return 0
        if req.get("urgent"):
            # The same locked process plays the cue before synthesis; it
            # cannot overlap another utterance, even with online TTS latency.
            tone=Path(folder)/"urgent.wav"
            write_emergency_tone(tone)
            try:
                subprocess.run(["/usr/bin/afplay",str(tone)],check=True,timeout=2,pass_fds=inherited)
            except (OSError,subprocess.SubprocessError):
                pass
        audio=Path(folder)/"speech.aiff"
        if sys.platform=="darwin" and (code in voices or code=="en"):
            subprocess.run(render_command(req,voices,audio),check=True,timeout=9)
        else:
            from gtts import gTTS
            audio=Path(folder)/"speech.mp3"
            gTTS(req["text"],lang=code,timeout=8).save(str(audio))
        playback=["/usr/bin/afplay"]
        if code=="te" and audio.suffix==".mp3":
            playback+=["-r","1.15"]
        subprocess.run(playback+[str(audio)],check=True,timeout=12,pass_fds=inherited)
    return 0

def supervise(folder, stop_event, language=None):
    import threading
    voices=installed_voices()
    if language in ROAD_WARNINGS:
        threading.Thread(target=warm_road_cache,args=(folder,voices,language,stop_event),daemon=True).start()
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
                        child=subprocess.Popen(command_for(cached_road_request(folder,pending),voices),start_new_session=True,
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

