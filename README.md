# Smart Assit | Godot assistive vision lab

A low-resource, simulation-first prototype inspired by Kumari & Hammady (2026), DOI [10.1007/s00530-025-02139-z](https://doi.org/10.1007/s00530-025-02139-z).

## Phase 1 (40% scope)

Godot 4.3 Compatibility renderer; procedural indoor corridor; first-person movement and collisions; clean RGB camera capture; real COCO YOLOv8-N ONNX inference (320px) in browser WASM; normalized boxes, direction classification and rate-limited browser speech. No scene labels, raycast distance or fake outputs are supplied to the AI. AI runs on request, approximately one frame per second or slower depending on CPU.

## Run without installing on your laptop

Use the GitHub Actions Web-build artifact from a successful workflow. The intended deployment is GitHub Pages (Settings > Pages > Source: GitHub Actions, if not already enabled). Open the hosted URL once deployment succeeds. Browser downloads engine/model assets into normal browser cache; no project checkout or local tools needed. Browser compute is still required. The Godot native editor preview is movement-only.

Build from a cloud workspace: run the workflow commands using Godot 4.3-stable export templates and Python 3.11, or use GitHub Actions. For parser tests: `node --test tests/decoder.test.cjs`.

Controls: WASD movement, arrow keys look, R reset, Start AI + voice and Stop AI buttons.

## Evidence and limitations

See [milestone checklist](docs/MILESTONE.md). Source written does not establish a verified 40% milestone until runtime checks pass. A pretrained real-image detector may miss stylized models. No navigation safety claim; no distance, OCR, tracking, or custom training in Phase 1. Browser speech voice availability depends on browser/OS. No images are uploaded or persisted by application code.

Dependencies: Godot (MIT), ONNX Runtime (MIT), Ultralytics YOLOv8 (AGPL-3.0 or commercial license; comply with applicable terms before distribution). The model is exported by CI rather than committing binary weights.

## Voice-only language selection

At startup, Smart Assit speaks the three choices, then listens for the spoken name Telugu, English, or Hindi. No language buttons are shown. The recognized language is confirmed aloud and subsequent browser AI announcements use it. An unrecognized name triggers another spoken prompt. The browser may require one initial interaction to unlock audio or allow microphone permission; that interaction never selects a language. Chrome is recommended.

For native macOS Godot preview, install the microphone helper once from the repository directory:

```bash
python3 -m venv .voice-venv
.voice-venv/bin/python -m pip install -r scripts/voice-requirements.txt
open -a Godot project.godot
```

Run the scene with F5. Allow microphone access in macOS System Settings > Privacy & Security > Microphone if asked. Wait for the prompt and tone, then speak the name. The helper records a five-second sample and uses the online Google speech recognition service; the audio is sent to that service, not stored by Smart Assit. Local macOS speech voices are preferred, with online gTTS as a fallback. Internet access is required for recognition. Native Godot remains movement-only after language selection; full AI uses the web build. The browser may use its platform speech service and matching voice availability varies.
