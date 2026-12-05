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
from native_speech import command_for
with patch("native_speech.sys.platform","darwin"):
    voices={"en":"EnglishVoice","te":"TeluguVoice","hi":"HindiVoice"}
    for code in voices:
        cmd=command_for({"language":code,"text":"test"},voices)
        assert ("-r" not in cmd) if code=="en" else (cmd[cmd.index("-r")+1]==("280" if code=="te" else "235"))
print("English default, Telugu 280 and Hindi 235 wpm checks passed")

from native_speech import installed_voices
with patch("native_speech.sys.platform","darwin"), patch("native_speech.subprocess.check_output",return_value="Voice One    en_IN    # Hello\nVoice Two    te_IN    # నమస్కారం\nVoice Three  hi_IN    # नमस्ते"):
    assert installed_voices()=={"en":"Voice One","te":"Voice Two","hi":"Voice Three"}
print("Native voice discovery regex checked for all languages")
