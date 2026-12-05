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

GAP_SECONDS = .30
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

def command_for(req, voices):
    code=req["language"]
    if sys.platform=="darwin" and (code in voices or code=="en"):
        command=["/usr/bin/say"]
        if code!="en":
            command+=["-r","280" if code=="te" else "235"]
        if code in voices:
            command+=["-v",voices[code]]
        return command+[req["text"]]
    return [sys.executable,str(Path(__file__).with_name("voice_language.py")),"--speak",code,req["text"]]

def supervise(folder, stop_event):
    voices=installed_voices()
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
                cancelled=(not valid(active_key,keys,now-heartbeat_at) or
                           now-child_started>MAX_SPEECH_SECONDS or
                           (pending is not None and pending["id"]!=active_id))
                if finished or cancelled:
                    outcome=("done" if child.returncode==0 else "failed") if finished and not cancelled else "cancelled"
                    if not stop_process(child):
                        # Fail closed: retain ownership and retry termination, not playback.
                        time.sleep(.05)
                        continue
                    child=None
                    quiet_until=time.monotonic()+GAP_SECONDS
                    publish(state,{"id":active_id,"busy":False,"result":outcome})
            now=time.monotonic()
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
                        child=subprocess.Popen(command_for(pending,voices),start_new_session=True,
                                               pass_fds=(fd,),stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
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
