# Smart Assit

Smart Assit is a browser-based assistive vision simulator for a university engineering project. Walk through a Godot 4.3 campus corridor and see what a pretrained YOLOv8 Nano detector identifies in the simulated smart-glasses camera. The browser runs inference and speech on the device. The simulator is a research prototype and should not be used for navigation.

## Demonstrate in a browser

Open the deployed site or a hosted `smart-assit-web` artifact from GitHub Actions in a WebGL 2 browser. The artifact is a static site. Serve its contents over HTTP or HTTPS as a directory, with `index.html` and its companion files together.

1. Click **Start AI** and wait for **AI running** and the processed frame counter.
2. Walk with **WASD** and look with the **arrow keys**. Press **R** or select **Reset position** to return to the entrance.
3. Watch the two pedestrians from the entrance, then turn toward the first classroom and observe how detections change. The camera and inference timing controls are independent.
4. Select **Inspect analyzed frame** to display the actual image behind the latest boxes. Switch it off to resume the live view.
5. Toggle **Voice assistance** independently of AI. A browser with an installed English speech voice can announce the startup message and detections. Select **Stop** to cancel speech and pause inference.

A blank detection list gives no assurance about the path. Speech or model failures are reported in the dashboard.

## Develop and verify in the cloud

Use Godot **4.3-stable** with the matching Web export templates, Python **3.11**, Node.js **22**, and Chromium. Install the versioned exporter packages using the workflow commands, then run these commands from the checkout. [GitHub Actions workflow](.github/workflows/build.yml)

```bash
npm ci --ignore-scripts
touch node_modules/.gdignore
npm test
godot --headless --path . --editor --import
python scripts/export_model.py
npm run build:web
python scripts/check_model.py
```

In one terminal run `python -m http.server 8765 --bind 127.0.0.1 --directory build`. In another run `npx playwright install --with-deps chromium` on a supported runner, then `npm run test:browser`. If compatible Chromium is already installed, set `CHROMIUM_BIN` to its executable instead. The browser suite writes screenshots and measurements to `evidence/`.

## Delivery

- See the rigged student implementation and real browser captures. [Rigged student](docs/RIGGED_STUDENT.md)
- See the updated Godot visuals and measured browser cost. [Visual upgrade](docs/VISUAL_UPGRADE.md)
- View the architecture and asset provenance. [Architecture](docs/ARCHITECTURE.md)
- Review the milestone checklist, verified behavior, and evidence. [Milestone report](docs/MILESTONE.md)
- Follow the Pages setup and walkthrough. [Deployment and demo](docs/DEMO.md)

## Language selection

On startup, select Telugu, English, or Hindi before using the simulator. The selected language is confirmed visually and spoken using an available OS/browser voice. The Web build also offers a microphone button for recognizing language names (browser support and permission required); button selection works without microphone access. Subsequent AI announcements use the selected language; less-common object classes use a generic localized object description. Native Godot is still a movement-only preview with language-selection speech. Chrome is recommended for browser voice recognition. If a matching voice is unavailable, install one in your operating system; browser speech may depend on the OS or online services.
