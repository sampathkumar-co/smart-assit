"""Latest-only native speech with visibility heartbeat and cancellable child process."""
import json
import os
import re
import signal
import subprocess
import sys
import time
from pathlib import Path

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
    if child is None or child.poll() is not None:
        return
    try:
        os.killpg(child.pid,signal.SIGTERM)
        child.wait(timeout=.25)
    except (OSError,subprocess.TimeoutExpired):
        try:
            os.killpg(child.pid,signal.SIGKILL)
            child.wait(timeout=.25)
        except (OSError,subprocess.TimeoutExpired):
            pass

def valid(key, keys, age):
    return bool(key) and key in keys and age <= .55

def installed_voices():
    if sys.platform != "darwin":
        return {}
    try:
        lines=subprocess.check_output(["/usr/bin/say","-v","?"],text=True,timeout=5).splitlines()
        result={}
        for line in lines:
            match=re.match(r"^(.+?)\\s+([a-z]{2}_[A-Z]{2})\\s+#",line)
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
    try:
        while not stop_event.is_set() and not (folder/"stop").exists():
            now=time.monotonic()
            heartbeat=read(folder/"speech-valid.json")
            if heartbeat and heartbeat.get("tick")!=last_tick:
                last_tick=heartbeat.get("tick")
                heartbeat_at=now
                keys=heartbeat.get("keys",[])
            if child is not None:
                if not valid(active_key,keys,now-heartbeat_at) or now-child_started>12:
                    stop_process(child)
                    child=None
                    publish(state,{"id":active_id,"busy":False,"result":"cancelled"})
                elif child.poll() is not None:
                    publish(state,{"id":active_id,"busy":False,"result":"done" if child.returncode==0 else "failed"})
                    child=None
            req=read(folder/"speech.json")
            if req and req.get("id")!=last_id:
                last_id=req["id"]
                if child is not None:
                    stop_process(child)
                    publish(state,{"id":active_id,"busy":False,"result":"cancelled"})
                    child=None
                active_id=last_id
                active_key=req.get("key","")
                if req.get("text") and valid(active_key,keys,now-heartbeat_at):
                    try:
                        child=subprocess.Popen(command_for(req,voices),start_new_session=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
                        child_started=time.monotonic()
                        publish(state,{"id":active_id,"busy":True,"result":"playing"})
                    except OSError:
                        publish(state,{"id":active_id,"busy":False,"result":"failed"})
                else:
                    publish(state,{"id":active_id,"busy":False,"result":"cancelled"})
            time.sleep(.025)
    finally:
        stop_process(child)
