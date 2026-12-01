# Milestone 1: target 40% by December 3, 2026

The weights below are our proposed work breakdown, not an official college grade. The complete project totals 100%.

| Scope | Weight | Acceptance check |
|---|---:|---|
| Project and build setup | 5% | Cloud workflow successfully exports Web application |
| Godot corridor, obstacles, signs | 10% | Rendered scene inspected |
| First-person virtual glasses | 5% | WASD and arrows work; collision verified |
| YOLOv8-N detection | 10% | Real ONNX inference on a known photo and actual simulated frame; report any misses |
| Godot-to-AI bridge | 5% | Real RGB frame crosses JS bridge, inference counter increments and overlay aligns |
| Voice announcements | 5% | Audible left/ahead/right announcement, cooldown and stop verified |
| Distance estimation | 15% | Later |
| Tracking | 10% | Later |
| OCR | 10% | Later |
| Custom data/training | 10% | Later |
| Dashboard/voice commands | 10% | Later |
| Final testing/report | 5% | Later |

Source implementation is not equivalent to validated completion. Unit tests only test the output parser and alert logic; they cannot demonstrate model accuracy. The simulated scene intentionally contains low-poly objects: pretrained COCO detection may miss them. Report failures, do not hardcode detections. No distance or safe-path claim is made.

## Manual demonstration

1. Open the Web build in a WebGL2-capable browser.
2. Click Start AI + voice, wait for model ready. Model loads from the same website, ORT loads from jsDelivr.
3. Move toward a chair using WASD, turn using arrow keys. Try both chair and mannequin at varied distances; record detection and non-detection.
4. Watch processed frame count, bounding boxes and labels. Listen for announcements.
5. Press Stop AI. Confirm overlay clears and speech stops. Start again.
6. Simulate network/model-load failure; verify explicit unavailable status.
7. Keep results as evidence, including browser, timings and misses.

The research paper used Unity, smart glasses, YOLOv8 variants, distance estimation and OCR. We replace hardware/Unity with Godot and browser AI in this milestone. Later stages need real-world and supervised validation.
