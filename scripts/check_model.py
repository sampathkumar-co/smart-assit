"""Real-image positive control, not a claim of simulated-scene accuracy."""
from pathlib import Path
import json
from ultralytics import YOLO
from ultralytics.utils import ASSETS
out = Path("evidence")
out.mkdir(exist_ok=True)
image = ASSETS / "bus.jpg"
assert image.is_file(), "Missing positive-control image"
model = YOLO("build/yolov8n.onnx", task="detect")
result = model.predict(str(image), imgsz=320, conf=.35, device="cpu", verbose=False)[0]
objects = [result.names[int(c)] for c in result.boxes.cls.tolist()]
(out / "photo-control.json").write_text(json.dumps({"detected": objects}, indent=2))
assert "person" in objects or "bus" in objects, f"Positive control failed: {objects}"
print("Positive control labels:", objects)
