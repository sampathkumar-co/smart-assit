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

## Language selection

On startup, select Telugu, English, or Hindi before using the simulator. The selected language is confirmed visually and spoken using an available OS/browser voice. The Web build also offers a microphone button for recognizing language names (browser support and permission required); button selection works without microphone access. Subsequent AI announcements use the selected language; less-common object classes use a generic localized object description. Native Godot is still a movement-only preview with language-selection speech. Chrome is recommended for browser voice recognition. If a matching voice is unavailable, install one in your operating system; browser speech may depend on the OS or online services.
