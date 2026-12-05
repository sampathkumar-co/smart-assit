"""Positive control for native pixel preprocessing, real ONNX inference, and localization."""
import json
from pathlib import Path
import numpy as np
import onnxruntime as ort
from ultralytics.utils import ASSETS
from native_detector import infer, decode, PHRASES
model=ort.InferenceSession("build/yolov8n.onnx",providers=["CPUExecutionProvider"])
items=infer(model, ASSETS/"bus.jpg")
assert any(x["label"] in ("person","bus") for x in items),items
assert all(0<=v<=1 for d in items for v in d["box"])
raw=np.zeros((1,84,2),dtype=np.float32)
raw[0,:4,0]=[160,160,80,100];raw[0,4,0]=.9
raw[0,:4,1]=[160,160,80,100];raw[0,4,1]=.8
result=decode(raw,640,360,.5,0,70)
assert len(result)==1 and result[0]["label"]=="person" and result[0]["direction"]=="ahead"
assert "వ్యక్తి" in PHRASES["te"]["person"]["ahead"]
assert "व्यक्ति" in PHRASES["hi"]["person"]["ahead"]
assert "person" in PHRASES["en"]["person"]["ahead"]
Path("evidence/native-detector.json").write_text(json.dumps({"positive_control":items,"synthetic_decode":result},indent=2))
print("Native ONNX positive control:",[d["label"] for d in items])
