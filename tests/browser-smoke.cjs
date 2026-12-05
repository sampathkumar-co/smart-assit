const assert = require("node:assert/strict");
const fs = require("node:fs");
const { chromium } = require("playwright");

const url = "http://127.0.0.1:8765/index.html";
const evidence = "evidence";
const snapshot = () => ({
  ai: JSON.parse(window.smartAssistState()),
  sim: window.__smartAssistTelemetry,
});
const ui = { start: [873, 207], stop: [1000, 207], voice: [1036, 285], speed: [1017, 342], interval: [925, 392] };

async function wait(page, condition, arg, timeout = 30000) {
  const handle = await page.waitForFunction(condition, arg, { timeout });
  await handle.dispose();
}

async function pressUntil(page, key, condition) {
  await page.keyboard.down(key);
  try {
    await wait(page, condition);
  } finally {
    await page.keyboard.up(key);
  }
}

async function reset(page) {
  await pressUntil(page, "KeyR", () => {
    const p = window.__smartAssistTelemetry.pose;
    return Math.abs(p[0]) < .02 && Math.abs(p[2] - 4) < .02 && Math.abs(p[3]) < .02;
  });
}

function trackErrors(page) {
  const errors = [];
  page.on("pageerror", error => errors.push(error.message));
  page.on("console", message => {
    if (message.type() === "error") errors.push(message.text());
  });
  return errors;
}

async function open(page, observeSpeech = false) {
  await page.addInitScript(observe => {
    window.__smartAssistSmoke = true;
    window.__speechEvidence = { requests: [], events: [] };
    if (observe && window.speechSynthesis) {
      const speak = window.speechSynthesis.speak.bind(window.speechSynthesis);
      window.speechSynthesis.speak = utterance => {
        window.__speechEvidence.requests.push(utterance.text);
        for (const event of ["start", "end", "error"]) {
          utterance.addEventListener(event, info => {
            window.__speechEvidence.events.push({ event, text: utterance.text, error: info.error });
          });
        }
        speak(utterance);
      };
    }
  }, observeSpeech);
  const response = await page.goto(url, { timeout: 120000 });
  assert.equal(response.status(), 200);
  await wait(page, () => Boolean(window.__smartAssistTelemetry));
}

async function checkNavigation(page) {
  const checks = {};
  const pose = async () => (await page.evaluate(snapshot)).sim.pose;
  await pressUntil(page, "KeyW", () => window.__smartAssistTelemetry.pose[2] < 3.45);
  checks.forward = await pose();
  await pressUntil(page, "KeyS", () => window.__smartAssistTelemetry.pose[2] > 4.35);
  checks.backward = await pose();
  await reset(page);
  await pressUntil(page, "KeyD", () => window.__smartAssistTelemetry.pose[0] > .5);
  checks.right = await pose();
  await pressUntil(page, "KeyA", () => window.__smartAssistTelemetry.pose[0] < -.5);
  checks.left = await pose();
  await pressUntil(page, "ArrowLeft", () => window.__smartAssistTelemetry.pose[3] > .28);
  await pressUntil(page, "ArrowUp", () => window.__smartAssistTelemetry.pose[4] > .16);
  checks.rotation = await pose();
  await reset(page);
  checks.reset = await pose();
  await pressUntil(page, "KeyD", () => {
    const sim = window.__smartAssistTelemetry;
    return sim.collisions > 0 && sim.pose[0] > 3;
  });
  checks.wall = (await page.evaluate(snapshot)).sim;
  assert.ok(checks.wall.pose[0] <= 3.25);
  await reset(page);
  await pressUntil(page, "KeyA", () => window.__smartAssistTelemetry.pose[0] < -.86);
  await wait(page, () => Math.abs(window.__smartAssistTelemetry.velocity_x) < .01);
  await pressUntil(page, "KeyW", () => window.__smartAssistTelemetry.first_contact.length > 0);
  checks.furniture = (await page.evaluate(snapshot)).sim;
  const [hitX, hitZ, , normalZ] = checks.furniture.first_contact;
  assert.ok(hitX > -1.8 && hitX < -.85 && hitZ > 1.06 && hitZ < 1.58 && normalZ > .7,
    "Expected frontal chair contact before the capsule reached the chair: " + checks.furniture.first_contact);

  await reset(page);
  return checks;
}

async function recordPerformance(page) {
  return page.evaluate(async () => {
    const samples = [];
    let lastSequence = JSON.parse(window.smartAssistState()).seq;
    let ticks = 0;
    const start = performance.now();
    const wallStart = Date.now();
    await new Promise((resolve, reject) => {
      const timeout = setTimeout(() => reject(Error("Inference sampling timed out")), 60000);
      function tick() {
        ticks++;
        const state = JSON.parse(window.smartAssistState());
        if (state.seq !== lastSequence && state.latencyMs !== null) {
          lastSequence = state.seq;
          samples.push(state.latencyMs);
        }
        if (samples.length === 8) {
          clearTimeout(timeout);
          resolve();
        } else {
          requestAnimationFrame(tick);
        }
      }
      requestAnimationFrame(tick);
    });
    const elapsedMs = performance.now() - start;
    return {
      latencyMs: samples, renderCallbackHz: ticks * 1000 / elapsedMs,
      elapsedMs, wallElapsedMs: Date.now() - wallStart,
      logicalCores: navigator.hardwareConcurrency, agents: navigator.userAgent,
    };
  });
}

async function main() {
  fs.mkdirSync(evidence, { recursive: true });
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_BIN,
    headless: true,
    args: ["--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--disable-dev-shm-usage"],
  });
  const page = await browser.newPage({ viewport: { width: 1100, height: 650 } });
  const errors = trackErrors(page);
  try {
    await open(page, true);
    await wait(page, () => {
      const state = JSON.parse(window.smartAssistState());
      return state.error || state.frames >= 2;
    }, undefined, 90000);
    const baseline = await page.evaluate(snapshot);
    assert.equal(baseline.ai.error, false, baseline.ai.status);
    await wait(page, () => window.__smartAssistTelemetry.overlay.some(item => item.label === "person"), undefined, 45000);
    const aligned = await page.evaluate(snapshot);
    const person = aligned.sim.overlay.find(item => item.label === "person");
    assert.ok(person.score >= .30 && person.direction === "ahead");
    await wait(page,()=>window.__smartAssistTelemetry.analyzed_detections.some(d=>d.label==="person"&&Number.isFinite(d.distance_m)&&d.distance_m>0),undefined,45000);
    assert.ok(person.box.every(value => value >= 0 && value <= 1));
    const [x, y, w, h] = aligned.sim.viewport;
    assert.ok(x > 0 && y > 0 && Math.abs(w / h - 16 / 9) < .02);
    await page.screenshot({ path: evidence + "/simulator.png" });
    const [inspectX, inspectY, inspectW, inspectH] = aligned.sim.inspect_control;
    await page.mouse.click(inspectX + inspectW - 15, inspectY + inspectH / 2);
    await wait(page, () => {
      const sim = window.__smartAssistTelemetry;
      const ai = JSON.parse(window.smartAssistState());
      return sim.inspecting && sim.overlay_seq === ai.seq && sim.overlay.some(item => item.label === "person");
    });
    // The JS detector may finish a newer frame between wait() and evaluate().
    // Read the exact analyzed frame and its corresponding live detector state atomically.
    const handle = await page.waitForFunction(()=>{
      const sim=window.__smartAssistTelemetry, ai=JSON.parse(window.smartAssistState());
      return sim.inspecting&&ai.depthAccepted&&sim.analyzed_seq===ai.seq&&sim.overlay_seq===ai.seq&&sim.overlay.some(x=>x.label==="person")?{sim,ai}:false;
    },undefined,{timeout:45000});
    const analyzed=await handle.jsonValue();await handle.dispose();
    assert.equal(analyzed.sim.overlay.length, analyzed.ai.detections.length);
    assert.deepEqual(analyzed.sim.overlay,analyzed.sim.analyzed_detections);
    for (const [index, box] of analyzed.sim.overlay.entries()) {
      const detection = analyzed.ai.detections[index];
      assert.equal(box.label, detection.label);
      assert.equal(box.direction, detection.direction);
      assert.ok(Math.abs(box.score - detection.score) < 1e-6);
      assert.ok(box.box.every((coordinate, i) => Math.abs(coordinate - detection.box[i]) < 1e-6));
    }
    await page.screenshot({ path: evidence + "/analyzed-frame.png" });
    await page.mouse.click(inspectX + inspectW - 15, inspectY + inspectH / 2);
    await wait(page, () => !window.__smartAssistTelemetry.inspecting);
    console.log("Verified real RGB inference and exact frame overlay. Sampling performance…");
    const performance = await recordPerformance(page);
    const moving = (await page.evaluate(snapshot)).sim;
    assert.ok(Math.hypot(moving.walker[0] - baseline.sim.walker[0], moving.walker[1] - baseline.sim.walker[1]) > .03);

    await page.mouse.click(...ui.stop);
    await wait(page, () => JSON.parse(window.smartAssistState()).status === "AI stopped");
    const stoppedFrames = (await page.evaluate(snapshot)).ai.frames;
    assert.equal((await page.evaluate(snapshot)).ai.detections.length, 0);
    console.log("Testing movement, rotation, reset and collisions…");
    const movement = await checkNavigation(page);
    assert.equal((await page.evaluate(snapshot)).ai.frames, stoppedFrames);

    await pressUntil(page, "ArrowLeft", () => window.__smartAssistTelemetry.pose[3] > .42);
    await page.screenshot({ path: evidence + "/classroom-entrance.png" });
    await reset(page);
    await page.mouse.click(...ui.voice);
    await wait(page, () => !JSON.parse(window.smartAssistState()).voiceEnabled);
    await page.mouse.click(...ui.speed);
    await page.mouse.click(...ui.interval);
    await wait(page, () => window.__smartAssistTelemetry.speed > 2.6 && window.__smartAssistTelemetry.period > 1.4);
    const settings = (await page.evaluate(snapshot)).sim;
    await pressUntil(page, "ArrowLeft", () => window.__smartAssistTelemetry.pose[3] > .36);
    const mutedRequests = await page.evaluate(() => window.__speechEvidence.requests.length);
    await page.mouse.click(...ui.start);
    await wait(page, before => JSON.parse(window.smartAssistState()).frames > before + 1, stoppedFrames);
    const angled = await page.evaluate(snapshot);
    await page.screenshot({ path: evidence + "/angled-inference.png" });
    await reset(page);
    assert.equal(await page.evaluate(() => window.__speechEvidence.requests.length), mutedRequests);
    await page.mouse.click(...ui.voice);
    await wait(page, () => JSON.parse(window.smartAssistState()).voiceEnabled);
    await wait(page, count => window.__speechEvidence.requests.slice(count).some(text => / detected (ahead|on your (left|right))\./.test(text)), mutedRequests);
    const speech = await page.evaluate(() => ({ ...window.__speechEvidence, voices: speechSynthesis.getVoices().length }));

    await page.setViewportSize({ width: 960, height: 600 });
    await wait(page, () => document.querySelector("canvas").getBoundingClientRect().width <= 960);
    await page.screenshot({ path: evidence + "/compact.png" });

    // Validate all new environments in the actual exported Godot runtime.
    await page.setViewportSize({width:1100,height:650});
    for(const scene of ["classroom","road","park","corridor"]){
      const before=(await page.evaluate(snapshot)).ai.frames;
      await page.evaluate(s=>{window.__smartAssistRequestedScene=s;},scene);
      await wait(page,s=>window.__smartAssistTelemetry.scene===s,scene);
      await wait(page,n=>JSON.parse(window.smartAssistState()).frames>n,before,90000);
      const first=(await page.evaluate(snapshot)).sim.motion;
      assert.ok(first.moving.length>0,scene+" needs moving actors");
      assert.ok(first.stationary.length>0,scene+" needs stationary actors");
      await wait(page,initial=>{
        const current=window.__smartAssistTelemetry.motion;
        return current.moving.length===initial.moving.length&&current.moving.every((m,i)=>Math.hypot(m.position[0]-initial.moving[i].position[0],m.position[1]-initial.moving[i].position[1])>.025);
      },first,30000);
      const after=(await page.evaluate(snapshot)).sim.motion;
      assert.deepEqual(after.stationary,first.stationary);
      if(scene==="road")assert.ok(after.moving.some(a=>a.kind==="car"));
      await page.screenshot({path:evidence+"/environment-"+scene+".png"});
    }
    console.log("Testing real model-load failure and recovery…");
    const recoveryPage = await browser.newPage({ viewport: { width: 1100, height: 650 } });
    const recoveryErrors = trackErrors(recoveryPage);
    let blockModel = true;
    await recoveryPage.route("**/yolov8n.onnx", route => blockModel ? route.abort() : route.continue());
    await open(recoveryPage);
    await wait(recoveryPage, () => JSON.parse(window.smartAssistState()).error);
    const failed = (await recoveryPage.evaluate(snapshot)).ai.status;
    assert.match(failed, /Model load failed/);
    blockModel = false;
    await recoveryPage.mouse.click(...ui.start);
    await wait(recoveryPage, () => JSON.parse(window.smartAssistState()).frames >= 1);
    const recovered = (await recoveryPage.evaluate(snapshot)).ai;
    assert.equal(recovered.error, false);
    assert.deepEqual(errors.filter(error => !error.includes("GPU stall")), []);
    assert.deepEqual(recoveryErrors.filter(error => !/ERR_FAILED|GPU stall/.test(error)), []);
    fs.writeFileSync(evidence + "/browser-state.json", JSON.stringify({
      browser: browser.version(), alignment: analyzed, angled, browserErrors: errors, movement,
      performance, settings: { speed: settings.speed, interval: settings.period },
      speech, recovery: { failed, recovered, browserErrors: recoveryErrors },
    }, null, 2));
    console.log("Verified rendered person detection, overlay, movement and collisions, AI stop/restart, speech requests and model-load recovery.");
    console.log("Measured inference latencies (ms):", performance.latencyMs.join(", "));
  } catch (error) {
    await page.screenshot({ path: evidence + "/failure.png" }).catch(() => {});
    const current = await page.evaluate(() => window.smartAssistState ? {
      ai: JSON.parse(window.smartAssistState()), sim: window.__smartAssistTelemetry, speech: window.__speechEvidence,
    } : {}).catch(() => ({}));
    fs.writeFileSync(evidence + "/browser-errors.json", JSON.stringify({ error: String(error), errors, current }, null, 2));
    throw error;
  } finally {
    await browser.close();
  }
}

main().catch(error => { console.error(error); process.exitCode = 1; });
