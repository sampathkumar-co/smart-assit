"""Convert visible instance masks to YOLO boxes; keep deterministic split membership."""
import argparse, json, shutil
from collections import Counter
from pathlib import Path
import numpy as np
from PIL import Image
import yaml

p=argparse.ArgumentParser()
p.add_argument("raw",type=Path)
p.add_argument("out",type=Path)
args=p.parse_args()
classes=json.loads(Path("scripts/campus_classes.json").read_text())
manifest=json.loads((args.raw/"manifest.json").read_text())
counts={s:Counter() for s in ("train","val","test")}
for row in manifest:
    split=row["split"]; stem=row["stem"]
    rgb=args.raw/(stem+".png")
    mask=np.asarray(Image.open(args.raw/(stem+"-mask.png")).convert("RGB"),dtype=np.int16)
    h,w=mask.shape[:2]; labels=[]
    for record in row["labels"]:
        cls=record["class"]
        if not 0<=cls<len(classes): continue
        color=np.array(record["rgb"],dtype=np.int16)
        visible=np.max(np.abs(mask-color),axis=2)<=5
        for extra in record.get("extra_rgb",[]):
            visible |= np.max(np.abs(mask-np.array(extra,dtype=np.int16)),axis=2)<=5
        ys,xs=np.nonzero(visible)
        if len(xs)<55: continue
        x1,x2,y1,y2=xs.min(),xs.max()+1,ys.min(),ys.max()+1
        if x2-x1<6 or y2-y1<6: continue
        labels.append(f"{cls} {(x1+x2)/2/w:.6f} {(y1+y2)/2/h:.6f} {(x2-x1)/w:.6f} {(y2-y1)/h:.6f}")
        counts[split][classes[cls]]+=1
    image_dir=args.out/"images"/split; label_dir=args.out/"labels"/split
    image_dir.mkdir(parents=True,exist_ok=True); label_dir.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(rgb,image_dir/(stem+".png"))
    (label_dir/(stem+".txt")).write_text("\n".join(labels))
report={s:dict(c) for s,c in counts.items()}
(args.out/"coverage.json").write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
new_classes=set(classes[20:])
missing={s:[c for c in classes if counts[s][c]<((12 if s=="train" else 6) if c in new_classes else 3)] for s in counts}
if any(missing.values()): raise SystemExit("Insufficient visible class labels: "+str(missing))
data={"path":str(args.out.resolve()),"train":"images/train","val":"images/val","test":"images/test","names":dict(enumerate(classes))}
(args.out/"data.yaml").write_text(yaml.safe_dump(data,sort_keys=False))
