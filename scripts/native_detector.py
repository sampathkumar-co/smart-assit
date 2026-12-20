"""Native RGB-only YOLOv8 ONNX worker. Runs independently of Godot's UI thread."""
import json
import os
import sys
import threading
import shutil
from native_speech import supervise
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LABELS = ["person","bicycle","car","motorcycle","airplane","bus","train","truck","boat","traffic light","fire hydrant","stop sign","parking meter","bench","bird","cat","dog","horse","sheep","cow","elephant","bear","zebra","giraffe","backpack","umbrella","handbag","tie","suitcase","frisbee","skis","snowboard","sports ball","kite","baseball bat","baseball glove","skateboard","surfboard","tennis racket","bottle","wine glass","cup","fork","knife","spoon","bowl","banana","apple","sandwich","orange","broccoli","carrot","hot dog","pizza","donut","cake","chair","couch","potted plant","bed","dining table","toilet","tv","laptop","mouse","remote","keyboard","cell phone","microwave","oven","toaster","sink","refrigerator","book","clock","vase","scissors","teddy bear","hair drier","toothbrush"]
CAMPUS_LABELS = json.loads((ROOT/"scripts"/"campus_classes.json").read_text())
LEGACY_CAMPUS_LABELS = CAMPUS_LABELS[:20]
NAVIGATION_LABELS = set(CAMPUS_LABELS[20:])
PHRASES = json.loads((ROOT / "scripts" / "native_phrases.json").read_text(encoding="utf-8"))

def write_json(path, payload):
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False), encoding="utf-8")
    os.replace(tmp, path)

def read_json(path):
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, ValueError, OSError):
        return None

def decode(raw, width, height, scale, px, py, labels=LABELS, threshold=.30):
    import numpy as np
    a = np.asarray(raw)
    if a.ndim != 3 or a.shape[0] != 1:
        raise ValueError("Unexpected YOLO output")
    a = a[0]
    channels=4+len(labels)
    if a.shape[0] == channels:
        a = a.T
    if a.shape[1] != channels:
        raise ValueError("Unexpected detector vocabulary size")
    scores = a[:, 4:]
    cls = scores.argmax(1)
    conf = scores.max(1)
    candidates = []
    class_counts = {}
    is_campus = labels in (CAMPUS_LABELS, LEGACY_CAMPUS_LABELS)
    if is_campus:
        # Keep separate candidate pools so a dominant person/wall class cannot
        # fill every slot before small dustbins, poles and other classes.
        indices = np.concatenate([np.flatnonzero(cls==k)[np.argsort(-conf[cls==k])[:40]] for k in range(len(labels))])
        indices = indices[np.argsort(-conf[indices])]
    else:
        indices = np.argsort(-conf)[:300]
    for i in indices:
        p = float(conf[i])
        if not threshold < p <= 1 or not np.isfinite(a[i, :4]).all():
            continue
        x, y, w, h = [float(v) for v in a[i, :4]]
        b = [max(0., min(1., (x-w/2-px)/scale/width)),
             max(0., min(1., (y-h/2-py)/scale/height)),
             max(0., min(1., (x+w/2-px)/scale/width)),
             max(0., min(1., (y+h/2-py)/scale/height))]
        if b[2] <= b[0] or b[3] <= b[1]:
            continue
        k = int(cls[i])
        if is_campus and class_counts.get(k,0)>=5:
            continue
        if any(d["cls"] == k and iou(d["box"], b) > .45 for d in candidates):
            continue
        cx = (b[0]+b[2])/2
        candidates.append({"box":b,"score":p,"cls":k,"label":labels[k],
                           "direction":"left" if cx < 1/3 else "right" if cx > 2/3 else "ahead"})
        class_counts[k]=class_counts.get(k,0)+1
        if not is_campus and len(candidates)==20:
            break
    return candidates

def iou(a,b):
    inter = max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1]))
    return inter/max(1e-9,(a[2]-a[0])*(a[3]-a[1])+(b[2]-b[0])*(b[3]-b[1])-inter)

def infer(session, path, labels=LABELS, threshold=.30, roi=None):
    import numpy as np
    from PIL import Image
    with Image.open(path) as image:
        image = image.convert("RGB")
        original_width,original_height=image.size
        crop=None
        if roi and len(roi)==4:
            l,t,r,b=map(float,roi)
            w,h=r-l,b-t
            if w>0 and h>0:
                pad_x=max(.07,w*.45); pad_y=max(.07,h*.45)
                crop=(max(0,int((l-pad_x)*original_width)),max(0,int((t-pad_y)*original_height)),min(original_width,int((r+pad_x)*original_width)),min(original_height,int((b+pad_y)*original_height)))
                if crop[2]>crop[0] and crop[3]>crop[1]:
                    image=image.crop(crop)
                else:
                    crop=None
        width,height = image.size
        size=int(session.get_inputs()[0].shape[-1])
        scale = min(size/width,size/height)
        rw,rh = round(width*scale),round(height*scale)
        px,py = (size-rw)//2,(size-rh)//2
        canvas = Image.new("RGB",(size,size),(114,114,114))
        canvas.paste(image.resize((rw,rh),Image.Resampling.BILINEAR),(px,py))
        tensor = np.ascontiguousarray(np.asarray(canvas,dtype=np.float32).transpose(2,0,1)[None]/255)
    outputs = session.run(None,{session.get_inputs()[0].name:tensor})
    result=decode(outputs[0],width,height,scale,px,py,labels,threshold)
    if crop is not None:
        for d in result:
            b=d["box"]
            d["box"]=[(b[0]*width+crop[0])/original_width,(b[1]*height+crop[1])/original_height,(b[2]*width+crop[0])/original_width,(b[3]*height+crop[1])/original_height]
            cx=(d["box"][0]+d["box"][2])/2
            d["direction"]="left" if cx<1/3 else "right" if cx>2/3 else "ahead"
        result=[d for d in result if iou(d["box"],roi)>.20]
    return result

def main(folder, language="en"):
    folder.mkdir(parents=True,exist_ok=True)
    state_path=folder/"state.json"
    state={"ready":False,"busy":False,"error":False,"seq":-1,"frames":0,"detections":[],"status":"Loading native YOLO model","latencyMs":0,"voiceEnabled":True,"voiceAvailable":True,"voiceStatus":"On"}
    def publish(**changes):
        state.update(changes)
        write_json(state_path,state)
    publish()
    stop_event=threading.Event()
    speech_thread=threading.Thread(target=supervise,args=(folder,stop_event,language),daemon=True)
    speech_thread.start()
    try:
        import onnxruntime as ort
        options=ort.SessionOptions()
        options.intra_op_num_threads=2
        options.inter_op_num_threads=1
        session=ort.InferenceSession(str(ROOT/"build"/"yolov8n.onnx"),sess_options=options,providers=["CPUExecutionProvider"])
    except Exception as exc:
        publish(error=True,status="Native AI setup required: "+str(exc))
        stop_event.set()
        speech_thread.join(timeout=4)
        return 1
    campus=None
    campus_labels=[]
    navigation_model=False
    import ast
    for model_name,report_name,expected in (
        ("campus-navigation-yolov8n.onnx","navigation-holdout-metrics.json",CAMPUS_LABELS),
        ("campus-yolov8n.onnx","holdout-metrics.json",LEGACY_CAMPUS_LABELS),
    ):
        try:
            deployment=ROOT/"build"/model_name
            report=read_json(ROOT/"build"/report_name)
            if not deployment.is_file() or not report or report.get("accepted") is not True:
                continue
            per_class=report.get("per_class",{})
            if set(per_class)!=set(expected) or report.get("map50",0)<.55 or any(v.get("ap50",0)<.25 or v.get("recall",0)<.20 for v in per_class.values()):
                raise ValueError("Campus report does not satisfy the frozen gate")
            candidate=ort.InferenceSession(str(deployment),sess_options=options,providers=["CPUExecutionProvider"])
            names=ast.literal_eval(candidate.get_modelmeta().custom_metadata_map["names"])
            if [names[i] for i in range(len(expected))]!=expected or len(names)!=len(expected):
                raise ValueError("Campus model vocabulary mismatch")
            if 4+len(expected) not in candidate.get_outputs()[0].shape:
                raise ValueError("Campus output shape mismatch")
            campus=candidate
            campus_labels=expected
            navigation_model=expected==CAMPUS_LABELS
            break
        except Exception as exc:
            print("Campus model not enabled:",exc,flush=True)
    def model_status():
        return "COCO + trained 29-class YOLO navigation" if navigation_model else ("COCO + legacy campus · fixture navigation fallback" if campus else "COCO baseline · fixture navigation fallback")
    publish(ready=True,status="Native AI ready · "+model_status(),campus_model=campus is not None,navigation_model=navigation_model)
    last=-1
    try:
      while not (folder/"stop").exists():
        request=read_json(folder/"request.json")
        if request and isinstance(request.get("seq"),int) and request["seq"]>last:
            last=request["seq"]
            path=folder/f"frame-{last}.png"
            publish(busy=True)
            begin=time.perf_counter()
            try:
                detections=infer(session,path)
                if campus is not None:
                    try:
                        specialized=infer(campus,path,campus_labels,.25)
                        roi=request.get("roi")
                        if roi and not any(iou(d["box"],roi)>.35 and d["label"] not in ("wall","window","railing") for d in detections+specialized):
                            refined=infer(campus,path,campus_labels,.30,roi=roi)
                            specialized.extend(d for d in refined if not any(s["label"]==d["label"] and iou(s["box"],d["box"])>.45 for s in specialized))
                        for d in specialized:
                            d["navigation_yolo"]=navigation_model and d["label"] in NAVIGATION_LABELS
                        # A different label is not a duplicate. Keep each class
                        # until the live range association resolves overlap.
                        detections=[d for d in detections if not any(iou(d["box"],s["box"])>.50 and d["label"]==s["label"] for s in specialized)]+specialized
                        detections=sorted(detections,key=lambda d:d["score"],reverse=True)
                    except Exception as exc:
                        print("Campus inference failed; retaining COCO baseline:",exc,flush=True)
                        campus=None
                        navigation_model=False
                publish(seq=last,busy=False,frames=state["frames"]+1,detections=detections,
                        status="Native AI · "+model_status(),navigation_model=navigation_model,campus_model=campus is not None,latencyMs=round((time.perf_counter()-begin)*1000))
            except Exception as exc:
                publish(seq=last,busy=False,error=True,ready=False,status="Native inference failed: "+str(exc),detections=[])
                return 1
            finally:
                path.unlink(missing_ok=True)
        time.sleep(.02)
    finally:
        stop_event.set()
        speech_thread.join(timeout=4)
        if (folder/"stop").exists():
            shutil.rmtree(folder,ignore_errors=True)
    return 0

if __name__=="__main__":
    raise SystemExit(main(Path(sys.argv[1]),sys.argv[2] if len(sys.argv)>2 else "en"))

