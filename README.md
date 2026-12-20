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

## Voice-only language selection

At startup, Smart Assit speaks the three choices, then listens for the spoken name Telugu, English, or Hindi. No language buttons are shown. The recognized language is confirmed aloud and subsequent browser AI announcements use it. An unrecognized name triggers another spoken prompt. The browser may require one initial interaction to unlock audio or allow microphone permission; that interaction never selects a language. Chrome is recommended.

For native macOS Godot preview, install the microphone helper once from the repository directory:

```bash
python3 -m venv .voice-venv
.voice-venv/bin/python -m pip install -r scripts/voice-requirements.txt
open -a Godot project.godot
```

Run the scene with F5. Allow microphone access in macOS System Settings > Privacy & Security > Microphone if asked. Wait for the prompt and tone, then speak the name. The helper records a five-second sample and uses the online Google speech recognition service; the audio is sent to that service, not stored by Smart Assit. Local macOS speech voices are preferred, with online gTTS as a fallback. Internet access is required for recognition. Native Godot also supports object announcements after completing native AI setup below. The browser may use its platform speech service and matching voice availability varies.

## Multi-environment and multilingual assistant

The enhanced branch provides four collision-enabled procedural environments: corridor, classroom, road (moving and parked cars, crossing markings and pedestrians), and park. Switch from the environment toolbar or ask the browser voice assistant to change environments. Native macOS supports the environments and object announcements after setup below.

After the initial spoken confirmation, the web version starts AI and resumes speech recognition in the selected locale. Recognition pauses while the application speaks, then resumes. Example commands: "What is ahead?", "How many people?", "Switch to Hindi", "Open classroom", "Stop announcements", "Resume announcements". Telugu examples: "నా ముందు ఏముంది?", "హిందీ భాషకు మార్చు", "రోడ్డు తెరువు". Hindi examples: "सामने क्या है?", "तेलुगु भाषा चुनो", "कक्षा खोलो".

This is a bounded intent-based dialogue, not an unrestricted LLM. Answers use recent actual YOLO detections from the current camera pose; unknown/stale detections and unsupported safe-navigation requests receive explicit limitations. No environment metadata is supplied to the model. Speech recognition uses browser speech services and may require connectivity and microphone permission. No real-world safety claim is made.

### Live scenes and full-screen view

All scenes now include walking people and stationary obstacles; road traffic includes two moving cars and a parked car. Actor meshes and colliders move together. Scene switching retains the detector session and voice language, discards the old frame, and waits for the new camera before resuming inference. The native preview opens maximized. Use F11 or Full screen to enter fullscreen (browser permission may require a gesture); press F or Camera view to hide/show the side panel. Ongoing conversational voice commands are supported by the web export only; native AI supports object announcements after setup. The render view is enlarged in normal use, with an even larger camera-only view; YOLO input remains 320 pixels. The environment is a simulation, not real traffic behavior.

## Native Mac fullscreen and object announcements

Use the same source repository. After pulling the enhanced branch, run:

```bash
python3 -m venv .voice-venv
.voice-venv/bin/python scripts/setup_native_ai.py
open -na Godot --args --path "$PWD" --fullscreen
```

The setup script installs native ONNX Runtime and Pillow, reuses the already downloaded Smart Assit web model if present, or exports the original COCO-pretrained YOLOv8n model. An explicit model path may be supplied as an argument. Python 3.11 or 3.12 is recommended. Godot starts in a separate fullscreen window (not the embedded editor). After language selection the full camera takes over, with compact environment controls and AI status. F toggles the settings dashboard; F11 toggles window fullscreen. Native AI captures rendered RGB images, runs YOLO ONNX in a separate local process, and speaks recognized object names in the chosen language. It prioritizes central detections and limits repeated speech. Full ongoing conversational voice commands still require the browser version. Native speech may use online TTS if a matching macOS voice is unavailable. No ground-truth labels or scene geometry are used by the detector. No mobility safety claims.

## Object distance (simulation-only RGB + range fusion)

Each RGB capture also samples 64 × 36 physics rays from the same camera pose. YOLO identifies objects from RGB pixels alone. After inference, the range module associates samples within each bounding box using opaque collider IDs and rejects broad background surfaces, sparse samples and inconsistent ranges. Results show approximate camera-to-collision-surface distance in metres; unsupported or ambiguous samples remain unavailable. The range does not represent a validated physical depth sensor, and colliders may not exactly match visible meshes. Native and browser announcements include distance in the selected language; the browser also supports questions such as "How far is the chair?". Frame sequence matching prevents reuse across scenes. Speech rounds distances coarsely for clarity. Real-world operation requires independently validated depth estimation or a calibrated depth sensor; do not use this prototype for safety-critical navigation.

## Dedicated simulator detector training

A separate GitHub Actions workflow renders actual campus RGB images and training-only instance masks; it trains a 20-class YOLOv8n model from pretrained weights. Train, validation and test use different deterministic camera and lighting seeds with the same asset library. This evaluates simulator generalization, not real-world accuracy. The workflow checks per-class visible label coverage before training, reports per-class AP50/recall and mAP on test, and exports a deployable ONNX only if the predeclared holdout gate passes (mAP50 >= .55 and each class AP50 >= .25, recall >= .20). The COCO model remains available. After a successful accepted run, extract the campus-detector-validated artifact and place campus-yolov8n.onnx and holdout-metrics.json into build/. The native detector automatically loads the accepted model alongside COCO. The web export still uses COCO. Training labels never enter runtime inference. No physical mobility safety claims.

The default run requests 480 training views, plus 192 validation and 192 test views. Camera targets are sampled by class within each environment and animated actors are advanced between frames. Validation/test share the simulator's asset library, but not camera random seeds.

## Nearby object announcements
Native macOS defaults to a 0.5 s inference interval. Recognized detections with valid measured ranges are ordered by distance, even when on the left or right. Close objects have shorter cooldowns and shorter spoken phrases. A separate simulated range observation can report an **unidentified obstacle** within approximately 1.6 m when the camera classifier cannot name it; it requires multiple non-horizontal surface samples and does not assign a fabricated object category. Large wall surfaces can be associated with non-horizontal collision range. Queue entries older than 1.5 seconds are discarded rather than spoken late. Already playing audio may finish. These are experimental simulator features, not physical obstacle avoidance guarantees.

## Live native alert scheduling
The Mac runtime rechecks simulated range approximately every 160 ms, independently of RGB inference. A lower-height forward fan covers short obstacles when the camera crops them. Object names originate from recent RGB classifications associated with opaque collider IDs and expire after 1.8 s. A current range hit is required; unmatched nearby obstacles remain unidentified. Each collider has its own completed-speech history; newly encountered nearby objects are prioritized over repeats except immediate hazards ahead. Latest-only speech is cancellable and requires a fresh visibility heartbeat. This is simulator-only. Online TTS may be slow and classifier misses cannot guarantee a named alert.

### Live guidance revision
Native simulated body range covers nearly the full forward semicircle, at six heights, refreshed at a target 100 ms interval. Single close body hits are retained; live camera range uses sparse sampling to limit work. Close side obstacles have urgent priority as well as ahead hazards. Short urgent announcements omit precise distance to reduce speaking time; the HUD still displays distance. Direction uses near-surface votes with hysteresis. Native local voices are discovered once and played directly at a faster rate; network fallback can still be delayed. Native default walking speed is 1.35 m/s (adjustable). Lower campus candidate threshold .25 is experimental and may increase false positives; names still require RGB detection and range association. No semantic scene metadata is used. Added a real physics geometry regression covering a low dustbin beside a more distant person and a passed obstacle.

### Clear close-obstacle guidance
Distinct campus classes have separate candidate budgets so high-scoring people cannot consume the entire detection list. Localized horizontal surfaces such as bin lids can contribute to range association. Unclassified narrow body hits up to 3.5 m remain eligible. Newly observed nearby obstacles can interrupt a more distant or repeated announcement, while an immediate ahead hazard is protected. Named and unnamed alerts include the measured distance to 0.1 m, with natural left/right wording. Native captions display the submitted speech and flag playback failures. Actual audio timing and semantic recall on the Mac remain unverified; no physical navigation safety guarantees.

### Semantic recovery for close objects
A localized unlabeled range footprint can request one padded RGB crop; crop detections map back to the image and must overlap the region. Localized footprint overlap is a fallback for strict inner-box association. Previously recognized names persist up to 15 seconds only while the same opaque collider remains continuously measured (400 ms continuity window). Generic alerts can be replaced by a confirmed name. No scene-label lookup or forced chair classification. Extra crop inference may increase CPU time. Unrecognized objects still require generic warnings.

### Native panoramic vision and traffic awareness
Native macOS uses three independent RGB cameras in the same simulated world: the forward camera and left/right cameras yawed by 75 degrees, each side using a 90-degree horizontal field of view. Combined nominal horizontal coverage is approximately 240 degrees. Fullscreen camera mode displays real left/right camera insets. The existing native detector scans the views in rotation; it does not infer labels from simulator metadata. Live body-range sensing spans +/-120 degrees. Road mode increases the simulated range envelope to 18 m for recognized vehicles and measures relative closing speed from repeated range observations. Fast-closing vehicles receive early priority and localized approach alerts; stationary side vehicles can also be announced. Closing time is time toward proximity, not a predicted collision or crossing permission. The web build remains front-camera only. Multi-camera rendering and inference may increase native processing load; actual Mac timing is unverified. This simulator is not a validated road mobility aid.

### Closest-only voice mode (native macOS)
Among current eligible measured obstacles across the panoramic scan, only the closest is displayed in the live detection summary and is authorized to speak. The closest object's cooldown results in silence, not a farther object's announcement. A change in nearest object invalidates the old speech heartbeat and cancels the old alert. Object identity, direction, distance, approaching motion information, and existing language-specific speech rates are preserved. This user-selected policy supersedes earlier traffic urgency and fairness rules: a farther approaching vehicle is deliberately not announced while a nearer object is present. This is suitable for simulator experimentation only, not safe real-world road guidance.

### Hazard-first, nearest-next native voice policy
This supersedes strict closest-only mode. Current measured hazards (fast-closing returns, recognized vehicles within 4.5 m, obstacles directly ahead within 0.8 m) receive the first warning. Relative closing is monitored in all native scenes, with the existing larger road range. After a completed warning, the scheduler returns to the closest ordinary obstacle, not a queue of farther items. Hazards can repeat after 3–6 seconds or on escalation, and higher urgency can interrupt ordinary audio. Audio remains limited to a single current target. Relative range change does not establish a vehicle's exact trajectory or safe crossing. The rule is simulator-specific and has not been validated for real-world navigation.

### Clear road speech
Road mode uses short location-first phrases, whole metres qualified as approximate at 3 m or more, and 'very close' within 0.8 m. Moving warnings describe observed relative closing ('getting closer'), not an inferred direction of travel. Urgent hazards begin with a caution cue. Ordinary road announcements use longer repeat intervals and 1.5 m distance-change thresholds; immediate hazards retain shorter repeats. Median separated range slopes and a recent opening-range check reduce stale approaching warnings. Audio is cancelled on a confirmed opposite-side change or receding motion. Existing indoor phrases and speech rates are unchanged. These remain experimental simulator observations, not instructions that it is safe to cross or steer into a lane.

### Serialized voice playback
The native supervisor owns one audio process group at a time. Replacement waits for termination and reaping, followed by a 300 ms quiet interval. A shared per-user audio lock prevents concurrent native announcement sessions; a pending request remains acknowledged as waiting. Minor changes in ordinary object ranking no longer cause rapid interruptions. Immediate hazards can still preempt a less urgent warning, but audio is serialized. Linux subprocess tests exercise replacement and timing; actual macOS audio-device behavior remains to be verified.

### Transactional voice playback
Native guidance uses file synthesis and synchronous afplay rather than direct say output. Startup and obstacle speech share the same per-user audio lock. A 550 ms quiet interval follows audio termination. Godot sends one cancellation transaction, waits for acknowledgment, and recomputes the priority from current measurements before speaking again. Ordinary alerts finish rather than being cut by another normal alert; only imminent hazards or clearly obsolete warnings can cancel playback. A brief loss of a tracked object does not immediately truncate speech. Linux validation exercises process scheduling and priority; actual macOS audio remains unverified.

### Road moving-vehicle sentence sequencing
For road-mode moving vehicles, choose the closest eligible not-yet-announced moving vehicle by measured range, not closing-time rank. A moving-vehicle utterance is committed until its playback acknowledgment; changes in ordering or brief/continued visibility loss do not interrupt it. After the quiet interval, recompute the live candidate list, warn of the next eligible moving vehicle, then the nearest ordinary obstacle. Immediate non-traffic hazards can precede a vehicle when idle; stop, mute, reset and timeout still cancel. A previously announced vehicle can repeat when due after unheard vehicles. The 550 ms quiet gap and existing speech rates remain. Tests exercise actual Godot request/acknowledgment scheduling, not Mac speaker output. Radial motion estimates do not detect every crosswise vehicle, and committed sentences may become stale or delay other hazards; this is a simulator-only policy.

### Simulator road and footpath ground hazards
The native road scene includes recessed pothole, open drain and open manhole collision fixtures. Downward physics rays must measure a drop and hit the fixture before an alert is eligible; the name comes from a simulator fixture tag, not a trained YOLO class. English, Telugu and Hindi warnings share the existing serialized audio scheduler. The footpath chooses the nearest eligible obstacle; the road prioritizes moving vehicles, with imminent non-traffic hazards allowed first when idle. Once a moving vehicle sentence starts it still completes before a replacement. Telugu native speech requests 320 WPM (from 280); online fallback MP3 playback requests 1.15x speed. Actual voice rate depends on macOS and installed voices. This is simulator-only ground sensing and not real-world pothole detection or safe navigation.

### Road priority by speed and distance
This supersedes the earlier nearest-moving-vehicle ordering. Native road alerts rank eligible approaching vehicles by estimated time to within 1 metre, max(0, (range - 1 m) / relative radial closing speed). Shorter times are prioritized; equal times use nearer range. Approaching observations outrank receding vehicles. Existing cooldowns, imminent non-traffic hazard priority when idle, acknowledged one-sentence playback, and nearest-first footpath behavior are preserved. This is a proximity estimate, not time to collision: lateral trajectories, speed uncertainty and stale audio still limit the simulator, and no real-world safety claim is made.

### Road sensor cadence resilience
The earlier road motion estimator discarded observations after 350 ms, which could suppress all approaching warnings on slower rendering. Native road mode now retains at most seven range observations within 2 seconds, allows fresh samples across gaps up to 1 second, estimates velocity after at least three observations, and rejects stale history after longer gaps. Clear recent opening motion cancels the closing estimate. RGB classification continuity for currently measured road colliders uses the same 1 second limit; no warning is generated for an absent collider. Indoor behavior is unchanged. The regression reproduces 450 ms sample gaps and checks stale-history rejection; this is a simulated range estimator, not a physical warning guarantee.

On the road, if visible vehicles are still collecting first motion samples, the scheduler waits before starting a non-imminent ordinary or receding warning. A measured approaching vehicle or imminent hazard can still be announced immediately. The first-alert regression checks a nearer slower vehicle and a farther faster vehicle at the slow sample cadence.
The initial measurement wait is bounded to 1.2 seconds per continuously observed vehicle; when speed remains unavailable, the scheduler falls back to available distance observations instead of waiting indefinitely.

### Earlier approaching-object warnings
Native road range is now 30 m instead of 18 m; reliable fast closing observations may receive a generic warning before RGB classification supplies a name. A separated pair of samples with at least a 0.65 m range decrease and at least 3 m/s closing speed can trigger a provisional early warning; a robust median is used once available. A measured approach time of four seconds or less may replace ordinary speech, through the existing acknowledged cancellation/quiet-gap sequence. A moving-vehicle utterance still completes before the next moving-vehicle phrase. Footpath nearest-first selection and indoor range are unchanged. The regression tests measure the alert scheduler, not actual speaker onset. Range is simulation-only, radial approach is not collision prediction, and TTS/network latency or occlusion may still delay or prevent a warning.

### Zebra crossings, traffic signals, steps and staircases
The native simulator now detects painted zebra-crossing fixtures on a non-solid sensor layer, visible road signals with cycling red/green/yellow state, and raised single-step/four-step staircase collision geometry in road, corridor and park scenes. A line-of-sight ray must actually hit the tagged fixture; semantic class and lamp state are provided by the simulator, not a new YOLO model or pixel-level color classifier. Two visible paint samples are required for a crossing. Navigation voice phrases support English, Telugu and Hindi; signal state changes are eligible for alerts, moving vehicle warnings retain priority on road, and footpath closest-first behavior is preserved. Steps/stairs are hazard fixtures; the floating simulator player does not climb them. The signal cycle now controls scripted road car movement (see below), but no signal or crossing announcement means it is safe to cross. These are simulation-only perception features, not validated real-world crossing or stair guidance.

### 29-class YOLO navigation training (validation gated)
The navigation training workflow extends the original 20-class campus vocabulary with zebra crossing, staircase, step, pothole, open drain, open manhole and three signal-head state classes (traffic signal red/yellow/green). Training-only visible instance masks label the actual simulator geometry; signal head labels follow the rendered lamp state, with a union mask for the original generic traffic-light class. Additional class-targeted views and disjoint deterministic train/validation/test camera/lighting seeds improve coverage; all new classes require at least 12 train and 6 validation/test visible instances. The frozen mAP50/AP50/recall gate is unchanged.
The new accepted artifact is named campus-navigation-detector-validated. If and only if it is produced, extract campus-navigation-yolov8n.onnx and navigation-holdout-metrics.json into build/. The native worker prefers an accepted 29-class model and keeps the original 20-class model and COCO compatible as fallback. With the 29-class model active, navigation names and signal colors come from model detections associated with live anonymous collider range; fixture labels/state are not used for semantic alerts. An unclassified measured depression can still emit a generic warning. Before the accepted artifact is installed, the HUD explicitly says fixture navigation fallback. No real-world performance or physical safety is established. The web version still uses COCO.

### Predictive simulated moving-body contact alert
Native roadway sensing now samples 360 degrees, including behind the user; footpath and indoor directional coverage remain unchanged. For compact geometry actually hit by a physics ray, repeated observed body centers estimate relative velocity and a conservative circular envelope (collider extent plus .52 m). A constant-velocity intersection forecast up to 6 seconds supplements the existing radial approach estimate. A forecast within 4 seconds is prioritized, including crosswise and rear motion, and may replace a different lower-urgency sentence after acknowledged audio cancellation; the emergency quiet gap is 120 ms after termination, while normal sequencing retains 550 ms. Urgent requests use spoken warnings only; the older emergency tone has been removed. This is a simulated geometry forecast, not a real-world collision detector, and actual Mac playback onset has not been measured.



### Native road simulation: independent early collision forecast

The Godot road environment now has a separate, explicit simulation safety channel. It predicts up to six seconds ahead from the production car actors' scripted routes (including turnarounds), collider dimensions, and the player's current velocity. It does not wait for rendered camera visibility, a YOLO class, or range-history samples. It ranks predicted contacts by earliest time, allows a projected collision when entering the road, and stays silent for a stationary user on a safe footpath. These are **simulation ground-truth inputs**, not real-world object detection or a validated collision avoidance device. Ordinary YOLO and simulated depth recognition remain available.

The selected language's four short directional car warnings are prepared silently in the background from session startup. When available, cached warnings play directly, without online synthesis in the critical path; otherwise only the synthesized speech is played (no beep). The single audio supervisor still acknowledges previous playback termination before replacing a speech request. It starts before YOLO initialization. The HUD marks this channel as a SIM collision forecast. Audio generation and actual Mac playback timings depend on the available voice/network; a collision that is already imminent when the person changes direction cannot be guaranteed to receive advance speech.

Regression checks use both actual production car routes and collision shapes, record when a warning request is sent, and measure the first simulated physical overlap. Cached playback behavior is tested with a mocked Mac audio player; physical audio onset is not measured in headless tests.


### Spoken-only road alert priority

No road alert plays an emergency beep. Directional spoken warnings are cached persistently in the user's Godot data directory for subsequent runs, and local speech or the existing online speech fallback generates uncached warnings. The four warnings explicitly say a car is approaching. A car on a projected collision path is ranked first by predicted contact time; other approaching cars on the roadway are ranked by measured surface distance divided by relative closing speed (distance to a one-metre envelope), with nearest range breaking ties. The HUD shows vehicle speed, range and predicted contact/approach time. Receding vehicles do not enter this scripted-actor approach channel; stationary footpath users retain nearest-object behavior. The scripted actor data is simulation-only.

Ordinary competing road alerts wait for the current vehicle sentence to finish and are re-ranked with fresh measurements afterward. A substantially earlier forecast of contact within 1.5 seconds can cancel an older vehicle sentence, but only after the audio owner confirms termination; the next warning never plays simultaneously. Obsolete forecast warnings may be cancelled. Speech onset is still dependent on the device/voice cache, especially if an online voice must be generated. Automated tests verify the two actual production car routes, farther-faster ordering and serialized speech requests, and mock Mac audio commands to verify that no beep is requested.


### Directional traffic-light control
The two road signal heads now face their corresponding approaches. Painted stop bars sit before each side of the zebra crossing. Both scripted moving cars use the same direction-specific red/amber/green schedule as the lamps: on red or amber they brake and stop with their front bumper behind the stop bar, wait, then accelerate on green. A car that has already passed its stop line clears the crossing. A short all-red interval separates the opposing releases. Existing scripted route turnarounds are retained. This is a simulation of signal-controlled traffic, not a full road traffic engine.

The simulation collision predictor advances the same speed, braking, stop line and signal clock as the actual moving actors. Stopped cars are not announced as approaching traffic; ordinary obstacle sensing still applies. Regression checks cover the two real scene car actors stopping and remaining stopped on red, restarting on green, amber braking, all-red transitions and agreement with the predicted position.


### Pedestrian crossing guidance (native simulator)
The road signal cycle includes a dedicated 16-second pedestrian phase after the two directional vehicle phases. Both vehicle lights remain red during it. At either curb of the marked zebra crossing, the native voice scheduler issues a short WAIT or pedestrian CROSS instruction in English, Telugu or Hindi. A single red light is not permission to cross; neither are the brief all-red transition periods. The controller checks simulated vehicle occupancy/forecast throughout the required crossing interval and reserves time based on the configured player speed plus speech/reaction margin. Late or occupied windows produce WAIT. No crossing authorization is issued away from the zebra crossing. Cached speech and an expiration deadline prevent late queued crossing instructions; a changed phase cancels obsolete speech through the same acknowledged audio owner. These cues apply only to the scripted simulation, not real-world crossing decisions. Other obstacles and moving-car warnings remain active.



### Directional zebra-crossing guidance
Within 12 m along either simulated footpath, guidance locates the closest zebra crossing entrance relative to the player's current facing direction (ahead, left, right, or behind). Locate instructions say to stay on the footpath. At the entrance, a turn-and-wait instruction guides the player to face the opposite curb; the projected forward path must remain within the zebra crossing. Only then does the dedicated pedestrian phase, vehicle-envelope forecast, and remaining-time check allow the verbal "Move forward across the zebra crossing" instruction. Red/green alone never authorizes forward movement. Direction changes invalidate stale instructions; the same serialized speech owner and expiration deadline are retained. These cues use simulation geometry and scripted traffic, not real-world navigation validation.


## Physical MacBook RGB camera research mode

A separate, non-navigation camera bench runs the existing COCO ONNX model on real camera frames, not Godot data. No metric depth, road permission, speed, or physical collision prediction is claimed. Optional local spoken image descriptions are serialized, with no network TTS. Consent-based offline videos and the detection evaluator support independent annotation and timing reports. See [Physical camera validation](docs/REAL_CAMERA_VALIDATION.md) for setup, controlled bench testing, evidence collection, and current limitations. Do not use this prototype as a mobility aid.
