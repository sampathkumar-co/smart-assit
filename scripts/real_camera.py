"""MacBook RGB camera research mode, NOT an assistive navigation device.

Uses the existing COCO ONNX model, without any simulator geometry, simulated
range, traffic-clock data, or actionable navigation speech.
"""
import argparse
import ast
import hashlib
import io
import json
import math
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAX_AGE_SECONDS = .75
BANNER = "RGB BENCH ONLY | NOT NAVIGATION | NO MEASURED DISTANCE"


def normalize(detections):
    """Only bounded image observations cross the physical-mode boundary."""
    result = []
    for item in detections:
        label = item.get("label")
        box = item.get("box")
        score = item.get("score")
        if not isinstance(label, str) or not isinstance(box, (list, tuple)) or len(box) != 4:
            continue
        if not isinstance(score, (float, int)) or not math.isfinite(score) or not 0 <= score <= 1:
            continue
        if not all(isinstance(x, (float, int)) and math.isfinite(x) and 0 <= x <= 1 for x in box):
            continue
        x0, y0, x1, y1 = map(float, box)
        if x1 <= x0 or y1 <= y0:
            continue
        center = (x0 + x1) / 2
        result.append({"label": label, "score": float(score), "box": [x0,y0,x1,y1],
                       "image_side": "left" if center < 1/3 else "right" if center > 2/3 else "center",
                       "distance_m": None})
    return result


class LatestCamera:
    """Capture continuously; one latest-frame slot rather than a latency queue."""
    def __init__(self, cap, clock=time.monotonic):
        self.cap, self.clock = cap, clock
        self.lock = threading.Lock()
        self.stop = threading.Event()
        self.frame = None
        self.status = "starting"
        self.thread = threading.Thread(target=self._read, daemon=True)

    def start(self):
        self.thread.start()

    def _read(self):
        seq = 0
        try:
            while not self.stop.is_set():
                ok, frame = self.cap.read()
                stamp = self.clock()  # receipt time, not sensor exposure time
                with self.lock:
                    if not ok or frame is None or getattr(frame, "size", 0) == 0:
                        self.status = "camera_read_failed"
                        self.frame = None
                        return
                    seq += 1
                    self.frame = (seq, stamp, frame)
                    self.status = "ok"
        except Exception:
            with self.lock:
                self.status = "camera_read_failed"
                self.frame = None

    def snapshot(self):
        with self.lock:
            return self.status, self.frame

    def close(self):
        self.stop.set()
        self.thread.join(timeout=.3)
        # Some camera drivers block in read. Do not block shutdown on a
        # potentially stuck release; daemon capture ends with this process.
        if not self.thread.is_alive():
            self.cap.release()


def fresh(stamp, now=None):
    age = (time.monotonic() if now is None else now) - stamp
    return math.isfinite(age) and 0 <= age <= MAX_AGE_SECONDS


def observe(infer, frame, stamp, clock=time.monotonic, enforce_fresh=True):
    """Fail closed on stale or failed frames; no stale detections are returned."""
    if enforce_fresh and not fresh(stamp, clock()):
        return "stale_before_inference", [], 0.0
    start = clock()
    try:
        observations = normalize(infer(frame))
    except Exception:
        return "inference_failed", [], (clock()-start)*1000
    elapsed = (clock()-start)*1000
    if enforce_fresh and not fresh(stamp, clock()):
        return "stale_after_inference", [], elapsed
    return "ok", observations, elapsed


def sha256_file(path):
    digest=hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda:stream.read(1024*1024),b""):
            digest.update(chunk)
    return digest.hexdigest()


def make_inference(model):
    import cv2
    import onnxruntime as ort
    from native_detector import LABELS, infer
    options = ort.SessionOptions()
    options.intra_op_num_threads = 2
    options.inter_op_num_threads = 1
    session = ort.InferenceSession(str(model), sess_options=options, providers=["CPUExecutionProvider"])
    # The campus classifier is simulator-trained. Refuse it here.
    raw = session.get_modelmeta().custom_metadata_map.get("names")
    if raw is not None:
        names = ast.literal_eval(raw)
        if [names[i] for i in range(len(names))] != LABELS:
            raise ValueError("Expected the standard 80-class COCO model")
    shape = session.get_outputs()[0].shape
    if 84 not in shape:
        raise ValueError("Unexpected detector output; expected COCO YOLOv8")
    def detect(frame):
        ok, encoded = cv2.imencode(".png", frame)
        if not ok:
            raise RuntimeError("Frame encoding failed")
        return infer(session, io.BytesIO(encoded.tobytes()), LABELS, .35)
    return detect


class BenchSpeech:
    """Optional spoken image descriptions; no actions or distance estimates.
    The existing native lock and subprocess reaping prevent overlap.
    """
    def __init__(self, language):
        from native_speech import installed_voices, open_audio_lock
        self.lang = language
        self.voices = installed_voices()
        if language not in self.voices:
            raise RuntimeError("Requested local macOS voice not installed; omit --speak or install the voice")
        self.fd = open_audio_lock()
        self.child = None
        self.active = None
        self.last = {}
        self.quiet_until = 0.

    def phrase(self, observation):
        label, side = observation["label"], observation["image_side"]
        if self.lang == "en":
            return f"Camera view: possible {label}, image {side}."
        labels = {
            "te":{"person":"వ్యక్తి","chair":"కుర్చీ","car":"కారు","bus":"బస్సు","truck":"లారీ","bicycle":"సైకిల్","motorcycle":"మోటార్ సైకిల్","bottle":"సీసా","cup":"కప్పు","laptop":"ల్యాప్‌టాప్"},
            "hi":{"person":"व्यक्ति","chair":"कुर्सी","car":"कार","bus":"बस","truck":"ट्रक","bicycle":"साइकिल","motorcycle":"मोटरसाइकिल","bottle":"बोतल","cup":"कप","laptop":"लैपटॉप"}
        }
        word = labels[self.lang].get(label)
        if not word:
            return None
        if self.lang == "te":
            return "కెమెరా చిత్రంలో "+{"left":"ఎడమవైపు","right":"కుడివైపు","center":"మధ్యలో"}[side]+" "+word+" కనిపిస్తోంది."
        return "कैमरे की छवि में "+{"left":"बाईं ओर","right":"दाईं ओर","center":"बीच में"}[side]+" "+word+" दिखाई दे रहा है।"

    def update(self, observations, stamp):
        from native_speech import command_for, stop_process, try_lock
        import fcntl
        now = time.monotonic()
        valid = {(d["label"], d["image_side"]) for d in observations} if fresh(stamp, now) else set()
        if self.child is not None:
            if self.child.poll() is not None or self.active not in valid:
                if not stop_process(self.child):
                    return
                self.child = None
                self.active = None
                fcntl.flock(self.fd, fcntl.LOCK_UN)
                self.quiet_until = now+.55
            return
        if now < self.quiet_until or not fresh(stamp, now):
            return
        for d in sorted(observations, key=lambda x: -x["score"]):
            key = (d["label"], d["image_side"])
            phrase = self.phrase(d)
            if not phrase or now-self.last.get(key, -1e9)<8:
                continue
            if not try_lock(self.fd):
                return
            request = {"language": self.lang, "text": phrase, "expires_at": time.time()+.55}
            try:
                self.child = subprocess.Popen(command_for(request, self.voices), start_new_session=True,
                    pass_fds=(self.fd,), env={**os.environ, "SMART_ASSIT_AUDIO_FD":str(self.fd)},
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except OSError:
                fcntl.flock(self.fd, fcntl.LOCK_UN)
                raise
            self.active = key
            self.last[key] = now
            return

    def close(self):
        from native_speech import stop_process
        if self.child is not None:
            stop_process(self.child)
        os.close(self.fd)


def draw(cv2, frame, observations, status):
    h,w = frame.shape[:2]
    for d in observations:
        x0,y0,x1,y1 = d["box"]
        a,b = (round(x0*w), round(y0*h)), (round(x1*w), round(y1*h))
        cv2.rectangle(frame,a,b,(90,220,140),2)
        cv2.putText(frame,f'{d["label"]} {d["score"]:.2f} | {d["image_side"]}',(a[0],max(36,a[1]-5)),
                    cv2.FONT_HERSHEY_SIMPLEX,.5,(90,220,140),1,cv2.LINE_AA)
    cv2.rectangle(frame,(0,0),(w,27),(15,15,15),-1)
    cv2.putText(frame,BANNER,(6,19),cv2.FONT_HERSHEY_SIMPLEX,.43,(255,255,255),1,cv2.LINE_AA)
    cv2.putText(frame,status,(6,h-10),cv2.FONT_HERSHEY_SIMPLEX,.55,(20,180,255),2,cv2.LINE_AA)


def main():
    p = argparse.ArgumentParser(description=BANNER)
    source = p.add_mutually_exclusive_group()
    source.add_argument("--camera",type=int,default=0)
    source.add_argument("--video",type=Path,help="Consented recording for sequential offline evaluation")
    p.add_argument("--log",type=Path,help="Optional new JSONL file (detections only, no images)")
    p.add_argument("--max-frames",type=int,default=0)
    p.add_argument("--speak",choices=["en","te","hi"],help="Opt-in, local voices only")
    p.add_argument("--headless",action="store_true")
    args=p.parse_args()
    if args.max_frames < 0 or (args.video and args.speak):
        p.error("Speech is only for live bench mode; frame limit cannot be negative")
    import cv2
    model=ROOT/"build"/"yolov8n.onnx"
    if not model.is_file():
        p.error("COCO model missing; run scripts/setup_native_ai.py first")
    infer=make_inference(model)
    log = args.log.open("x",encoding="utf-8") if args.log else None
    def record(entry):
        if log:
            log.write(json.dumps(entry,allow_nan=False)+"\n")
            log.flush()
    record({"type":"session","mode":"offline_video" if args.video else "live_camera",
            "model_sha256":sha256_file(model),
            "source_video_sha256":sha256_file(args.video) if args.video else None,
            "metric_depth":False,"navigation_enabled":False,"timestamp_basis":"host_receipt_monotonic"})
    cap=None
    camera=None
    speech=None
    seq=last=processed=0
    previous_frame_time=time.monotonic()
    try:
        if args.speak:
            speech=BenchSpeech(args.speak)
        cap=cv2.VideoCapture(str(args.video)) if args.video else cv2.VideoCapture(args.camera,cv2.CAP_AVFOUNDATION if sys.platform=="darwin" else cv2.CAP_ANY)
        if not cap.isOpened():
            record({"type":"fault","reason":"camera_or_video_open_failed"})
            raise RuntimeError("Cannot open camera/video; verify camera permission first")
        if not args.video:
            camera=LatestCamera(cap)
            camera.start()
        print(BANNER,flush=True)
        while not args.max_frames or processed<args.max_frames:
            if camera:
                status,sample=camera.snapshot()
                if status=="camera_read_failed" or time.monotonic()-previous_frame_time>2:
                    record({"type":"fault","reason":"camera_read_failed" if status=="camera_read_failed" else "camera_timeout"})
                    raise RuntimeError("Camera unavailable; no current observations")
                if sample is None or sample[0]==last:
                    if sample and not fresh(sample[1]):
                        if speech:
                            speech.update([],sample[1])
                        if not args.headless:
                            import numpy as np
                            blank=np.zeros_like(sample[2])
                            draw(cv2,blank,[],"CAMERA STALE | no current observation")
                            cv2.imshow("Smart Assist | RGB research bench",blank)
                    if not args.headless and cv2.waitKey(1)&255 in (27,ord("q")):
                        break
                    time.sleep(.01)
                    continue
                seq,stamp,frame=sample
            else:
                ok,frame=cap.read()
                if not ok:
                    break
                seq+=1
                stamp=time.monotonic()
            previous_frame_time=time.monotonic()
            skipped=max(0,seq-last-1)
            last=seq
            status,obs,inference_ms=observe(infer,frame,stamp,enforce_fresh=bool(camera))
            receipt_ms=round((time.monotonic()-stamp)*1000,2)
            record({"type":"frame","frame_id":seq,"status":status,"skipped_before":skipped,"inference_ms":round(inference_ms,2),"receipt_to_result_ms":receipt_ms,"detections":obs})
            processed+=1
            if speech:
                speech.update(obs,stamp)
            if args.headless:
                print(f"frame {seq}: {status}, {len(obs)} image observations, {receipt_ms:.0f} ms",flush=True)
            else:
                # Display the annotated copy (camera producer never mutates it).
                annotated=frame.copy()
                draw(cv2,annotated,obs,status if obs else status+" | no reliable observation")
                cv2.imshow("Smart Assist | RGB research bench",annotated)
                if cv2.waitKey(1)&255 in (27,ord("q")):
                    break
            if status=="inference_failed":
                raise RuntimeError("Inference failed; stopped instead of reusing detections")
    finally:
        if speech: speech.close()
        if camera: camera.close()
        elif cap is not None: cap.release()
        if not args.headless: cv2.destroyAllWindows()
        if log: log.close()


if __name__=="__main__":
    try:
        main()
    except KeyboardInterrupt:
        pass
    except (RuntimeError,OSError,ValueError) as exc:
        print(f"BENCH STOPPED: {exc}",file=sys.stderr)
        raise SystemExit(1)
