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

# Dense high-confidence detections must not hide lower-confidence dustbins.
from native_detector import CAMPUS_LABELS
dense=np.zeros((1,4+len(CAMPUS_LABELS),31),dtype=np.float32)
for i in range(30):
    dense[0,:4,i]=[20+(i%6)*55,35+(i//6)*48,15,15]
    dense[0,4+CAMPUS_LABELS.index("person"),i]=.95
dense[0,:4,30]=[340,150,26,40]
dense[0,4+CAMPUS_LABELS.index("dustbin"),30]=.40
kept=decode(dense,416,416,1,0,0,CAMPUS_LABELS,.25)
assert any(d["label"]=="dustbin" for d in kept),kept
print("Dense scene: dustbin survives class-balanced candidate limit")

from PIL import Image
from tempfile import TemporaryDirectory
class CropSession:
    def get_inputs(self):
        return [type("Input",(),{"shape":[1,3,416,416],"name":"images"})()]
    def run(self,*args):
        value=np.zeros((1,4+len(CAMPUS_LABELS),1),dtype=np.float32)
        value[0,:4,0]=[208,208,170,170]
        value[0,4+CAMPUS_LABELS.index("chair"),0]=.85
        return [value]
with TemporaryDirectory() as temp:
    file=Path(temp)/"frame.png"
    Image.new("RGB",(640,480)).save(file)
    boxes=infer(CropSession(),file,CAMPUS_LABELS,.30,roi=[.3,.3,.7,.7])
    assert boxes and boxes[0]["label"]=="chair",boxes
    assert abs((boxes[0]["box"][0]+boxes[0]["box"][2])/2-.5)<.01,boxes
print("Localized ROI inference coordinate remap passed")

from native_detector import LEGACY_CAMPUS_LABELS,NAVIGATION_LABELS
assert len(LEGACY_CAMPUS_LABELS)==20 and len(CAMPUS_LABELS)==29 and len(NAVIGATION_LABELS)==9
for label in sorted(NAVIGATION_LABELS):
    raw=np.zeros((1,4+len(CAMPUS_LABELS),1),dtype=np.float32)
    raw[0,:4,0]=[208,208,90,100]
    raw[0,4+CAMPUS_LABELS.index(label),0]=.9
    preds=decode(raw,416,416,1,0,0,CAMPUS_LABELS,.25)
    assert len(preds)==1 and preds[0]["label"]==label,label
legacy=np.zeros((1,4+len(LEGACY_CAMPUS_LABELS),1),dtype=np.float32)
legacy[0,:4,0]=[208,208,80,80]; legacy[0,4,0]=.9
assert decode(legacy,416,416,1,0,0,LEGACY_CAMPUS_LABELS,.25)[0]["label"]=="person"
print("29-class decoding and legacy 20-class compatibility passed")
