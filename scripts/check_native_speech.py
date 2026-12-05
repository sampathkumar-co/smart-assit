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
