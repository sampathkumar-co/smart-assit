# Build, publish, and demonstrate

## GitHub Pages

1. Merge the milestone changes into `main` after the Web build checks pass.
2. In the repository, open **Settings → Pages** and set **Build and deployment → Source** to **GitHub Actions**.
3. Open **Actions → Smart Assit Web build → Run workflow**, select `main`, and set **Deploy to configured GitHub Pages** to true. Approve any `github-pages` environment gate if the repository requires it.
4. Wait for the deploy job and open the deployment URL from that job. The expected path is `https://sampathkumar-co.github.io/smart-assit/`.
5. Run the browser walkthrough below against the deployed URL. If publishing is unavailable, the successful workflow's `smart-assit-web` artifact contains the same compiled site and model, and `smoke-evidence` contains test results.

## Browser walkthrough

1. Use a desktop WebGL 2 browser and verify that the corridor, doors, windows, and pedestrians appear. Click **Start AI** and confirm that figures become outlined and the frame counter advances.
2. Use **WASD** and the arrow keys to walk toward a door and approach the first chair. Confirm solid obstacles block the camera capsule. Reset to the corridor entrance with **R**.
3. Switch to **Inspect analyzed frame** and compare each box with its captured object. Switch back to the live camera. Change the movement speed and inference interval sliders and repeat.
4. To verify audible speech, use a browser with a functioning OS speech service and an installed English voice. Confirm `speechSynthesis.getVoices()` lists a voice, allow audio for the page, then click **Start AI** with the voice switch on. Listen for the startup cue and for “person detected ahead” while facing the pedestrians. Check that the same warning does not repeat within ten seconds, that toggling voice off stops announcements, and that **Stop** cancels speech. Start again and retest. If the dashboard reports unavailable speech, check the browser's site audio permissions and installed voices.
5. Confirm that **Stop** clears boxes and stops the counter and that **Start AI** resumes processing. Camera movement remains available while AI is stopped.

For model-loading recovery, open a fresh tab with the browser cache disabled and block the `yolov8n.onnx` request using DevTools. Start AI and confirm the UI reports a model load error. Unblock the request and press **Start AI** again. The counter should resume without a page reload.
