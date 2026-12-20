"""Platform-independent heartbeat and process cancellation checks."""
import subprocess,sys
from native_speech import valid,stop_process
assert valid("55",["55","77"],.2)
assert not valid("55",["77"],.2)
assert not valid("55",["55"],.56)
child=subprocess.Popen([sys.executable,"-c","import time; time.sleep(60)"],start_new_session=True)
stop_process(child)
assert child.poll() is not None
print("Native speech heartbeat and process-group cancellation checks passed")

from unittest.mock import patch
from native_speech import render_command
with patch("native_speech.sys.platform","darwin"):
    voices={"en":"EnglishVoice","te":"TeluguVoice","hi":"HindiVoice"}
    for code in voices:
        cmd=render_command({"language":code,"text":"test"},voices,"test.aiff")
        assert ("-r" not in cmd) if code=="en" else (cmd[cmd.index("-r")+1]==("320" if code=="te" else "235"))
print("English default, Telugu 320 and Hindi 235 wpm checks passed")

from native_speech import installed_voices
with patch("native_speech.sys.platform","darwin"), patch("native_speech.subprocess.check_output",return_value="Voice One    en_IN    # Hello\nVoice Two    te_IN    # నమస్కారం\nVoice Three  hi_IN    # नमस्ते"):
    assert installed_voices()=={"en":"Voice One","te":"Voice Two","hi":"Voice Three"}
print("Native voice discovery regex checked for all languages")

# Integration test: run the real supervisor against short real subprocesses.
import json, threading, time
from pathlib import Path
from tempfile import TemporaryDirectory
from native_speech import supervise, publish, read, GAP_SECONDS
with TemporaryDirectory() as tmp:
    folder=Path(tmp)
    end=threading.Event()
    events=folder/"events.txt"
    def fake_command(req,voices):
        # Child process records actual start time; the second must wait for
        # cancellation plus a quiet gap, even for an immediate replacement.
        code="import sys,time; from pathlib import Path; p=Path(sys.argv[1]); f=p.open('a'); f.write(sys.argv[2]+' '+str(time.monotonic())+'\\n'); f.close(); time.sleep(float(sys.argv[3]))"
        return [sys.executable,"-c",code,str(events),str(req["id"]),".9" if req["id"]==1 else ".15"]
    def wait_for(predicate,timeout=4):
        limit=time.monotonic()+timeout
        while time.monotonic()<limit:
            if predicate():
                return
            time.sleep(.02)
        raise AssertionError("Speech supervisor timed out")
    with patch("native_speech.command_for",side_effect=fake_command), patch("native_speech.installed_voices",return_value={}):
        tick=0
        def heartbeat():
            nonlocal_dummy=0
            while not end.is_set():
                nonlocal_dummy+=1
                publish(folder/"speech-valid.json",{"tick":nonlocal_dummy,"keys":["one","two"]})
                time.sleep(.05)
        beat=threading.Thread(target=heartbeat)
        worker=threading.Thread(target=supervise,args=(folder,end))
        beat.start(); worker.start()
        try:
            publish(folder/"speech.json",{"id":1,"key":"one","language":"en","text":"one"})
            wait_for(lambda:events.exists() and len(events.read_text().splitlines())>=1)
            sent=time.monotonic()
            publish(folder/"speech.json",{"id":2,"key":"two","language":"en","text":"two"})
            wait_for(lambda:len(events.read_text().splitlines())>=2)
            second=float(events.read_text().splitlines()[1].split()[1])
            assert second-sent>=GAP_SECONDS-.04,(sent,second)
            wait_for(lambda:(read(folder/"speech-state.json") or {}).get("result")=="done")
        finally:
            end.set(); beat.join(timeout=2); worker.join(timeout=3)
        assert not worker.is_alive()
print("Real supervisor replacement and quiet-gap integration test passed")

# Verify the lock spans the playback gap across separate supervisors.
from native_speech import open_audio_lock, try_lock
import os
fd1=open_audio_lock()
fd2=open_audio_lock()
try:
    assert try_lock(fd1)
    assert not try_lock(fd2)
finally:
    os.close(fd1)
    os.close(fd2)
print("Cross-session audio exclusion passed")

# Urgent uncached speech must synthesize once, then play speech once.
from native_speech import play_request,EMERGENCY_GAP_SECONDS
with patch("native_speech.sys.platform","darwin"), patch("native_speech.subprocess.run") as play:
    play_request({"language":"en","text":"Caution","urgent":True},{"en":"EnglishVoice"})
    calls=[args[0][0] for args in play.call_args_list]
    assert len(calls)==2
    assert calls[0][0]=="/usr/bin/say" and calls[1][0]=="/usr/bin/afplay"
    assert calls[1][1].endswith("speech.aiff")
assert 0<EMERGENCY_GAP_SECONDS<GAP_SECONDS
print("Urgent uncached speech: no beep, exactly one speech playback")

# A prepared Telugu directional clip goes straight to playback, with no
# network synthesis or extra tone delay in front of the spoken instruction.
from native_speech import ROAD_WARNINGS,cached_road_request
with TemporaryDirectory() as tmp:
    folder=Path(tmp)
    path=folder/"road-te-behind.mp3"
    path.write_bytes(b"test-cache")
    req={"language":"te","cache_direction":"behind","text":ROAD_WARNINGS["te"]["behind"],"urgent":True}
    cached=cached_road_request(folder,req)
    assert cached["cached_audio"]==str(path)
    with patch("native_speech.subprocess.run") as play:
        play_request(cached,{})
        assert play.call_count==1
        assert play.call_args[0][0]==["/usr/bin/afplay","-r","1.15",str(path)]
    assert "cached_audio" not in cached_road_request(folder,{**req,"text":"wrong"})
print("Prepared Telugu road warning bypasses synthesis and preserves audio ownership")

# A late crossing instruction must never be played, even with cached speech.
from native_speech import ROAD_WARNINGS
with patch("native_speech.subprocess.run") as play:
    expired={"language":"te","text":ROAD_WARNINGS["te"]["cross_forward"],"cached_audio":"unused.mp3","expires_at":time.time()-1}
    assert play_request(expired,{})==1 and not play.called
with patch("native_speech.sys.platform","darwin"), patch("native_speech.subprocess.run") as play, patch("native_speech.time.time",side_effect=[100.,103.]):
    expired={"language":"en","text":ROAD_WARNINGS["en"]["cross_forward"],"expires_at":102.}
    assert play_request(expired,{})==1
    assert play.call_count==1 and play.call_args[0][0][0]=="/usr/bin/say"
print("Expired crossing instruction blocked before cached or synthesized playback")

