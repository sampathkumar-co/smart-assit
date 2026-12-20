"""Fine-tune a dedicated campus YOLOv8n and measure held-out simulation performance."""
import argparse,json,shutil
from pathlib import Path
import numpy as np
from ultralytics import YOLO
import onnx
import onnxruntime as ort
p=argparse.ArgumentParser()
p.add_argument("--data",default="training-data/dataset/data.yaml")
p.add_argument("--epochs",type=int,default=20)
p.add_argument("--device",default="cpu")
p.add_argument("--batch",type=int,default=8)
a=p.parse_args()
classes=json.loads(Path("scripts/campus_classes.json").read_text())
root=Path("training-results")
root.mkdir(exist_ok=True)
model=YOLO("yolov8n.pt")
model.train(data=a.data,epochs=a.epochs,imgsz=416,batch=a.batch,device=a.device,
            workers=2,seed=823,deterministic=True,project=str(root),name="fit",
            patience=10,plots=True,verbose=True)
best=root/"fit/weights/best.pt"
trained=YOLO(str(best))
metrics=trained.val(data=a.data,split="test",imgsz=416,device=a.device,workers=2,plots=True,project=str(root),name="holdout")
result={"scope":"synthetic simulator only; held-out camera/lighting seeds, shared asset library",
        "map50":float(metrics.box.map50),"map50_95":float(metrics.box.map),
        "classes":classes,"per_class":{}}
for idx,cls in enumerate(classes):
    match=np.where(metrics.box.ap_class_index==idx)[0]
    result["per_class"][cls]={"ap50":float(metrics.box.ap50[match[0]]) if len(match) else 0.0,
        "recall":float(metrics.box.r[match[0]]) if len(match) else 0.0}
# Freeze the gate before training. Do not deploy a weak or incomplete checkpoint.
result["accepted"]=result["map50"]>=.55 and all(v["ap50"]>=.25 and v["recall"]>=.20 for v in result["per_class"].values())
(root/"holdout-metrics.json").write_text(json.dumps(result,indent=2))
print(json.dumps(result,indent=2))
if result["accepted"]:
    exported=Path(trained.export(format="onnx",imgsz=416,opset=12,dynamic=False,simplify=False,nms=False,device="cpu"))
    onnx.checker.check_model(str(exported))
    sess=ort.InferenceSession(str(exported),providers=["CPUExecutionProvider"])
    assert sess.get_inputs()[0].shape==[1,3,416,416]
    assert 4+len(classes) in sess.get_outputs()[0].shape
    deployment=root/"deployment"
    deployment.mkdir(exist_ok=True)
    shutil.copyfile(exported,deployment/"campus-navigation-yolov8n.onnx")
    shutil.copyfile(root/"holdout-metrics.json",deployment/"navigation-holdout-metrics.json")
else:
    print("Holdout gate FAILED: checkpoint retained for research; no deployment artifact.")
