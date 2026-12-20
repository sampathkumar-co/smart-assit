# Physical camera research prototype — MacBook

**Not a mobility aid.** Do not use this mode to walk, navigate, cross a road,
avoid an obstacle, negotiate steps, or replace a cane or another mobility aid.
Test while seated or stationary with a sighted operator in a controlled indoor
space. The camera is RGB-only; no measured depth, world heading, speed,
time-to-contact, or traffic permission is supplied. Godot-only route and
collider data never enters this physical mode.

## Setup and initial bench check

From the project root, in Terminal (Python 3.11/3.12 recommended):

```bash
python3 -m venv .voice-venv
.voice-venv/bin/python scripts/setup_native_ai.py
.voice-venv/bin/python -m pip install opencv-python
.voice-venv/bin/python scripts/real_camera.py --camera 0
```

If macOS asks, grant the camera permission to the launching app. Only open the
camera with the user's permission. macOS Settings > Privacy & Security > Camera
lists camera permissions. Quit using Q or Escape. Ctrl-C also exits.
The window shows actual camera detections, model scores, and **image-relative**
left/center/right. The camera image is not mirrored intentionally. A blank
detection display is unknown, never a clear path. Close the simulator before
the bench to avoid conflicting audio sessions.

Optional local speech, e.g. `--speak te` (or `en` / `hi`), requires a matching
installed macOS voice. No network voice fallback in this mode. Telugu/Hindi
speech covers a limited common object vocabulary; all COCO detections remain
visible in the window. Spoken descriptions are of the camera image, not
directions to move. This is not guaranteed to announce every object.

## Collect evidence

1. Fix the MacBook in place. Use a consenting sighted operator or objects that
   can be moved on a desk; no blindfolded walking, stairs, traffic, or physical
   contact experiments. Start with a chair, person (with permission), bottle,
   cup, and laptop, one at a time.
2. Repeat at different positions (left/center/right), lighting levels, partial
   occlusion, clutter, and multiple objects. Include ordinary empty views and
   deliberately blocked lens. Inspect the display as well as whether it becomes
   stale when capture fails. Record actual errors, not just successful examples.
3. Take one optional metadata-only live log:

```bash
.voice-venv/bin/python scripts/real_camera.py --camera 0 --max-frames 100 --log camera-bench.jsonl
```

   Log stores observations, model fingerprint, status, dropped frame count and
   host receipt-to-result timing; it stores no pixels or audio. Logs can still
   contain observations about people and their surroundings; keep them private.
   A fresh file name is required. Host receipt time does not establish camera
   exposure, end-to-end display, or audio onset time.
4. For repeatable detection accuracy, record a short consented indoor clip
   separately, then replay it offline:

```bash
.voice-venv/bin/python scripts/real_camera.py --video indoor-test.mov --headless --log indoor-predictions.jsonl
```

   Independently annotate selected frames of that exact clip, including explicit
   empty frames. Frame numbering is one-based from the first decoded frame.
   Boxes are normalized xyxy coordinates, not pixels. Determine the ground truth
   without using model predictions. Include every visible object in the declared
   COCO evaluation scope. The evaluator compares all COCO labels represented in
   reference or prediction data, so incomplete ground truth can inflate apparent
   false positives. Unannotated frames are reported, not counted as accurate.

Example annotation JSON (**illustration only, not measured data**):

```json
{
  "video_sha256": "replace_with_sha256_of_the_exact_clip",
  "frames": [
    {"frame_id": 1, "objects": [
      {"label": "chair", "box": [0.15, 0.20, 0.45, 0.90]}
    ]},
    {"frame_id": 2, "objects": []}
  ]
}
```

On Mac, `shasum -a 256 indoor-test.mov` gives the file fingerprint.
Run the evaluator:

```bash
.voice-venv/bin/python scripts/evaluate_real_camera.py --log indoor-predictions.jsonl --annotations indoor-truth.json --output indoor-report.json
```

The report includes precision and recall at IoU 0.5, per-class counts,
annotated coverage, missing/failed-frame counts, and host-result p50/p95.
It is **not mAP**, and is not a safety certification. Missing and failed
annotated frames are counted as misses. Replay timing is not live camera or
speaker latency.

## Readiness evidence checklist

| Gate | Required evidence | Current status |
|---|---|---|
| RGB hardware capture | Mac permission, actual frames, successful inference | User's Mac not yet tested |
| Software error handling | Automated stale-frame, failure, and no-range checks | Automated tests |
| Real-world detection | Independent, consented clips and labels; class/lighting stratification | Not evaluated |
| Voice | Local voice presence, clear phrases, measured real-device playback and overlap | Not measured |
| Metric depth | Compatible calibrated physical depth sensing and ground truth | No external sensor |
| Motion/hazard estimates | Timestamped sensing, independent distance/motion truth, environmental challenges | Not validated |
| Intended-user evaluation | Qualified orientation and mobility specialist and appropriate study/ethics process | Not started |
| Independent safety review | Evidence review, failure handling, usability validation, documented limitations | Not started |

For this bench phase, require startup and deliberate failure to be visible,
stale observations to be cleared, no navigation directives to be produced,
and every labelled test failure to be recorded. Do not turn a good bench
precision/recall score into a claim of safety. Before any physical mobility
trial, obtain independent specialist review and appropriate supervised,
controlled procedures. Do not conduct tests in active traffic.

Technical references: [OpenCV video capture](https://docs.opencv.org/3.4.20/dd/d43/tutorial_py_video_display.html),
[ONNX Runtime Python API](https://onnxruntime.ai/docs/api/python/api_summary),
[Apple camera permission](https://support.apple.com/en-gb/guide/mac-help/mchlf6d108da/26/mac/26),
[FDA human factors considerations](https://www.fda.gov/medical-devices/human-factors-and-medical-devices/human-factors-considerations)
(as general human-factors guidance, not a claim of medical device approval).
