# Architecture

```mermaid
flowchart LR
    A["Campus and first-person camera"] --> B["640 × 360 Godot RGB viewport"]
    B --> C["PNG image and sequence over the JS bridge"]
    C --> D["320 × 320 letterbox and normalized RGB tensor"]
    D --> E["YOLOv8 Nano via single-threaded ONNX Runtime WASM"]
    E --> F["Confidence filter, per-class NMS and box normalization"]
    F --> G["Godot dashboard and camera overlay"]
    F --> H["Announcement policy and browser speech synthesis"]
    B --> I["Analyzed-frame preview"]
```

- `campus.gd` builds the corridor, classroom entrances, furnishings, pedestrians, and colliders. Static meshes are batched by material and the pedestrians use low-segment primitives. One pedestrian follows a fixed walk cycle and remains collision-enabled.
- `simulator.gd` owns the first-person controller, a dedicated 16:9 viewport, and the dashboard. A 1.62 m camera rides on a sliding capsule. Capture uses the camera viewport before drawing any labels or boxes. Live boxes are cleared after significant camera motion. Inspection mode pairs the result with its exact captured frame.
- `web/assist.js` decodes the rendered image and letterboxes it into a 320 × 320 RGB tensor. The bundled ONNX Runtime runs asynchronously in a Web Worker with one WASM thread. The browser bridge accepts one frame at a time and keeps the model session warm after Stop. A generation counter discards responses from an earlier run.
- Live inference uses a 0.30 score threshold and 0.45 per-class NMS IoU. Direction is based on the horizontal centre of the normalized bounding box divided into three regions. The announcement policy prioritizes the centre, then confidence. It applies a 3.5 s global cooldown and a 10 s cooldown for each repeated phrase.
- The app serves its JS, WASM and model from the same directory. The camera frames are processed in memory. The detector receives only image pixels and a sequence number. The Playwright harness enables read-only pose and display telemetry in its own browser session to verify simulator behavior.

## Assets and licenses

The corridor, furniture, people, and signboards are original procedural Godot geometry. There are no imported third-party meshes, textures, or fonts in the project.

Godot is distributed under the MIT license. The engine and templates come from the 4.3-stable release. [Godot license](https://godotengine.org/license/)

ONNX Runtime Web 1.20.1 is distributed under the MIT license. [ONNX Runtime license](https://github.com/microsoft/onnxruntime/blob/v1.20.1/LICENSE)

The ONNX detector is exported in CI from the official pretrained Ultralytics YOLOv8 Nano weights. The Ultralytics implementation and weights are available under AGPL-3.0 or a separate commercial license. Follow the upstream license terms when distributing the build. [Ultralytics licensing](https://www.ultralytics.com/license)
