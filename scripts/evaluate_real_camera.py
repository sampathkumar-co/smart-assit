"""Evaluate consented, independently annotated video observations, not safety."""
import argparse
import json
import math
from collections import defaultdict
from pathlib import Path


def iou(a,b):
    overlap=max(0,min(a[2],b[2])-max(a[0],b[0]))*max(0,min(a[3],b[3])-max(a[1],b[1]))
    area=(a[2]-a[0])*(a[3]-a[1])+(b[2]-b[0])*(b[3]-b[1])-overlap
    return overlap/area if area>0 else 0.


def percentile(xs,p):
    if not xs: return None
    return round(sorted(xs)[max(0,math.ceil(len(xs)*p)-1)],2)


def validate_box(box):
    if not isinstance(box,list) or len(box)!=4 or not all(isinstance(x,(int,float)) and math.isfinite(x) and 0<=x<=1 for x in box) or box[2]<=box[0] or box[3]<=box[1]:
        raise ValueError("Invalid normalized xyxy annotation")


def evaluate(rows, annotations):
    sessions=[r for r in rows if r.get("type")=="session"]
    if len(sessions)!=1 or sessions[0].get("mode")!="offline_video":
        raise ValueError("Accuracy evaluation requires one sequential offline-video log")
    if not annotations.get("video_sha256") or annotations["video_sha256"]!=sessions[0].get("source_video_sha256"):
        raise ValueError("Annotation/video fingerprint mismatch")
    truth=annotations.get("frames",[])
    if not truth:
        raise ValueError("No independently annotated frames")
    actual={}
    for row in rows:
        if row.get("type")=="frame":
            frame=row["frame_id"]
            if not isinstance(frame,int) or frame<1 or frame in actual:
                raise ValueError("Invalid or duplicate frame ID")
            actual[frame]=row
    totals=defaultdict(lambda: {"tp":0,"fp":0,"fn":0})
    seen=set()
    missing=failed=0
    times=[]
    for frame in truth:
        key=frame["frame_id"]
        if not isinstance(key,int) or key<1 or key in seen:
            raise ValueError("Invalid/duplicate annotated frame")
        seen.add(key)
        gt=frame["objects"]
        for g in gt:
            validate_box(g["box"])
            if not isinstance(g["label"],str) or not g["label"]:
                raise ValueError("Missing truth label")
        row=actual.get(key)
        if row is None:
            missing+=1
        elif row.get("status")!="ok":
            failed+=1
        else:
            latency=row.get("receipt_to_result_ms")
            if isinstance(latency,(int,float)) and math.isfinite(latency) and latency>=0:
                times.append(latency)
        det=row.get("detections",[]) if row and row.get("status")=="ok" else []
        unmatched=set(range(len(gt)))
        for d in sorted(det,key=lambda x:-x["score"]):
            validate_box(d["box"])
            label=d["label"]
            matches=[(iou(d["box"],gt[i]["box"]),i) for i in unmatched if gt[i]["label"]==label]
            best=max(matches,default=(0,-1))
            if best[0]>=.5:
                totals[label]["tp"]+=1
                unmatched.remove(best[1])
            else:
                totals[label]["fp"]+=1
        for i in unmatched:
            totals[gt[i]["label"]]["fn"]+=1
    def metrics(t):
        tp,fp,fn=t["tp"],t["fp"],t["fn"]
        return {**t,"precision":tp/(tp+fp) if tp+fp else None,"recall":tp/(tp+fn) if tp+fn else None}
    aggregate={key:sum(t[key] for t in totals.values()) for key in ("tp","fp","fn")}
    return {"evaluation":"descriptive_detection_only","real_world_safety_validated":False,
            "model_sha256":sessions[0].get("model_sha256"),"video_sha256":annotations["video_sha256"],
            "iou_threshold":.5,"annotated_frames":len(seen),"logged_frames":len(actual),
            "unannotated_logged_frames":len(set(actual)-seen),"missing_annotated_frames":missing,
            "failed_annotated_frames":failed,"latency_samples":len(times),
            "receipt_to_result_p50_ms":percentile(times,.5),"receipt_to_result_p95_ms":percentile(times,.95),
            "overall":metrics(aggregate),"per_class":{k:metrics(v) for k,v in sorted(totals.items())}}


def main():
    p=argparse.ArgumentParser()
    p.add_argument("--log",type=Path,required=True)
    p.add_argument("--annotations",type=Path,required=True)
    p.add_argument("--output",type=Path)
    a=p.parse_args()
    report=evaluate([json.loads(line) for line in a.log.read_text().splitlines() if line.strip()],json.loads(a.annotations.read_text()))
    rendered=json.dumps(report,indent=2,allow_nan=False)
    if a.output:
        with a.output.open("x") as f: f.write(rendered+"\n")
    print(rendered)

if __name__=="__main__":
    main()
