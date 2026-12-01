# 40% milestone verification

Cloud run on December 1, 2026 using Godot 4.3-stable, Python 3.11, and Chromium 156 with software WebGL 2.

| Module | Weight | Result |
|---|---:|---|
| Project and build setup | 5% | Cloud import and Web export verified. GitHub Actions is configured to run the same checks and package evidence. |
| Godot 3D environment | 10% | Corridor, room entrances, furniture, windows, lighting and moving pedestrian inspected in actual browser captures. |
| First-person movement and camera | 5% | Movement, rotation, reset, and collisions verified with browser key input. Camera sits 1.62 m above the player. |
| YOLOv8 object detection | 10% | ONNX inference detected people and a bus in a reference photo, and people and a chair in rendered views. Some viewpoints produced a chair/bench confusion. |
| Godot–AI integration | 5% | Actual RGB bridge, inference counter, direction and exact-frame overlay verified. |
| Voice assistance | 5% | Browser speech requests, mute, cooldown and restart verified. Audible playback remains open because cloud Chromium reported zero voices. |

## Test report

| # | Check | Evidence and outcome |
|---|---|---|
| 1 | Godot compilation | Headless import and Web export exited successfully. No script parse errors. |
| 2 | Scene initialization | Browser initialized the world and moving pedestrian. Godot's headless dummy renderer emitted one null-mesh diagnostic. It did not appear in the Web run. |
| 3 | Forward and backward movement | Real W and S key presses changed Z in opposite directions. |
| 4 | Left and right movement | Real A and D key presses changed X in opposite directions. |
| 5 | Camera rotation | Arrow-key input changed both yaw and pitch. |
| 6 | Wall collision | Player stopped at X = 3.24 m and reported a physics collision. |
| 7 | Furniture collision | The chair blocked the capsule at Z = 1.36 m on first contact. The regression latches the physics contact before the capsule can slide around the edge. [Contact evidence](validation/chair-contact.json) |
| 8 | Reset | R restored position and camera orientation. |
| 9 | RGB camera capture | Real Godot camera pixels reached the Web detector with the dashboard excluded. |
| 10 | Image preprocessing | Mocked tests checked RGB channel normalization, tensor shape and box unpadding. The same path received real browser frames. |
| 11 | YOLOv8 model load | Real ONNX model loaded in Chromium using ONNX Runtime Web WASM. |
| 12 | Real-image inference | The reference photo produced person, bus, person, person. |
| 13 | Simulator-frame inference | Entrance view detected people at 84% and 66%. A view facing the first door detected a chair at 60% and a person at 80%. Bench and chair scores overlapped on the entrance view's foreground chair. |
| 14 | Bounding-box alignment | Inspection mode paired the captured image with the matching model sequence. Playwright compared normalized coordinates and labels and the screenshot was inspected visually. Moving objects can shift before a live overlay arrives. |
| 15 | Direction identification | Real detections produced ahead, left and right directions across the two views. Unit tests exercised direction boundaries. |
| 16 | Voice announcement | Real browser Speech Synthesis received “person detected ahead.” It returned `synthesis-failed` with zero available voices. Audible verification is pending on a voice-enabled browser. [Demo procedure](DEMO.md) |
| 17 | Speech cooldown | Mocked timers verified the 3.5 s global cooldown and 10 s per-phrase suppression, including after an intervening different announcement. |
| 18 | AI start and stop | Runtime UI clicks stopped the counter, cleared detections, restarted inference and verified voice independently muted. |
| 19 | Error recovery | Blocking the model download forced a real fetch error. Unblocking and clicking Start AI recovered without reloading. Mocked tests covered inference errors and stale results after stop. |
| 20 | Browser compatibility | Chromium WebGL 2 passed at 1100 × 650 and rendered the 960 × 600 compact layout. The unpacked release ZIP also loaded its model and WASM assets and ran inference under the Pages-style /smart-assit/ subpath. Other browsers were outside this run. |

All 17 original regression tests passed, plus two new speech policy tests. The Web suite and photo control used the exported model and real data. [Browser results](validation/browser-state.json) · [Photo control](validation/photo-control.json)

## Measured performance

Eight consecutive warm inferences took **184–324 ms**, with a **192 ms median**, in headless Chromium on a five-logical-core cloud machine with software WebGL 2. These times include browser PNG decode, preprocessing, worker inference, and postprocessing. Godot capture and PNG encode are outside the timer.

The browser recorded **16.0 animation callbacks per second** during that sample, with eight inferences over **7.93 seconds** at the 1.0 s interval. The unbatched development run recorded 6.8 callbacks per second in a separate sample. These are cloud measurements and laptop performance varies.

The Godot scene pack is about **27 KiB**. The uncompressed model is about **12 MiB**, the Godot Web engine about **34 MiB**, and the ONNX Runtime WASM about **11 MiB**. Geometry batching, the fixed capture viewport, modest lighting, a single WASM worker, and one in-flight inference keep runtime work bounded.

## Actual browser captures

- Entrance with the detector output over its exact source frame. [Analyzed frame](screenshots/analyzed-frame.png)
- Different camera angle with the chair correctly detected. [Classroom angle with AI](screenshots/angled-inference.png)
- Door, signboard and furniture inspection with AI stopped. [Classroom entrance](screenshots/classroom-entrance.png)
- Smaller browser layout with inference running. [960 × 600 dashboard](screenshots/compact.png)

Distance, tracking, OCR, custom training and advanced voice commands remain outside this milestone.
