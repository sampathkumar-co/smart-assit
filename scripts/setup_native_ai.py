"""Install native detector dependencies and reuse or export the official YOLOv8n model."""
import shutil
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
target = root / "build" / "yolov8n.onnx"
target.parent.mkdir(exist_ok=True)
subprocess.check_call([sys.executable,"-m","pip","install","-r",str(root/"scripts"/"native-requirements.txt")])
if not target.is_file():
    candidates = [Path(x).expanduser() for x in sys.argv[1:]]
    for base in [Path.home(),Path.home()/"Downloads",root.parent]:
        candidates += list(base.glob("smart-assit-web*/yolov8n.onnx"))
    existing = next((p for p in candidates if p.is_file()),None)
    if existing:
        shutil.copyfile(existing,target)
    else:
        subprocess.check_call([sys.executable,"-m","pip","install","ultralytics>=8.3.40,<9","onnx>=1.17,<2"])
        subprocess.check_call([sys.executable,str(root/"scripts"/"export_model.py")],cwd=root)
import onnxruntime as ort
session=ort.InferenceSession(str(target),providers=["CPUExecutionProvider"])
assert session.get_inputs()[0].shape == [1,3,320,320], "Incorrect detector input shape"
assert session.get_outputs()[0].shape in ([1,84,2100],[1,2100,84]), "Incorrect detector output shape"
print("Native AI model ready:",target)
