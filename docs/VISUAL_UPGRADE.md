# Godot visual upgrade

These are captures from the running Godot 4.3 Web export in Chromium.

- [Previous milestone view](screenshots/analyzed-frame.png)
- [Updated corridor with real detections](screenshots/visual-upgrade/corridor.png)
- [Classroom angle with real detections](screenshots/visual-upgrade/classroom-ai.png)
- [Classroom view with AI stopped](screenshots/visual-upgrade/classroom.png)

## Implementation

- The campus uses procedural oak grain, staggered stone tiles and a painted outdoor view. The floor texture includes soft daylight bands and mullion shadows. Godot adds soft contact decals beneath the furniture and pedestrians. Recessed window trim, noticeboards, fixture housings and a planter add depth to the existing corridor.
- The pedestrians use original Godot geometry. The near character has a backpack, straps, longer sleeves, articulated knees and opposing arm swing. This pass retains the project's procedural assets.
- The live RGB viewport renders at 896 × 504. Godot downsamples the image to 640 × 360 for the bridge, while YOLOv8 Nano still sees a 320 × 320 input. Inspection mode shows the full-resolution source frame with its normalized detections.

## Validation

All 19 regression tests passed. The Chromium integration run verified real RGB inference, exact-frame overlay, movement, collisions, start and stop, and recovery from a failed model fetch. In the classroom angle, the model reported a person at 86% and both chair and bench labels on the foreground chair at 43% and 45%. This pass did not establish an improvement in furniture classification.

The eight warm browser inference samples ranged from 173 to 348 ms, with a median of 286 ms. The same cloud machine measured 10.6 browser animation callbacks per second during sampling in software WebGL. The previous milestone sample was 192 ms median and 16.0 callbacks per second. These are two cloud runs, and the larger viewport and textured scene cost more in this setup. [Raw run data](validation/visual-upgrade.json)
