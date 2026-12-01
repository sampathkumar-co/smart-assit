"""Export an actual COCO-pretrained YOLOv8 Nano model for browser inference."""
from pathlib import Path
import shutil
import onnx
from ultralytics import YOLO

root = Path(__file__).resolve().parents[1]
out = root / "build"
out.mkdir(exist_ok=True)
model = YOLO("yolov8n.pt")
path = Path(model.export(format="onnx", imgsz=320, opset=12, dynamic=False,
                         simplify=False, nms=False, device="cpu"))
onnx.checker.check_model(str(path))
shutil.copyfile(path, out / "yolov8n.onnx")
print("Validated ONNX model:", out / "yolov8n.onnx")
