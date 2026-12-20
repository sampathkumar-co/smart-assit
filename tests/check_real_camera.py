import sys
from pathlib import Path
import unittest
import time
import threading
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
from real_camera import LatestCamera, fresh, normalize, observe, make_inference
from evaluate_real_camera import evaluate

D={"label":"person","score":.9,"box":[.1,.2,.3,.6],"distance_m":123,"direction":"ahead","should_cross":True}
class FakeFrame:
    size=5
class FakeCamera:
    def __init__(self):
        self.counter=0
        self.released=False
        self.ready=threading.Event()
    def read(self):
        self.counter+=1
        if self.counter>5:
            self.ready.set()
            time.sleep(.02)
            return False,None
        return True,FakeFrame()
    def release(self):
        self.released=True

class Tests(unittest.TestCase):
    def test_no_sim_fields(self):
        result=normalize([D])[0]
        self.assertEqual(result["image_side"],"left")
        self.assertIsNone(result["distance_m"])
        self.assertNotIn("should_cross",result)
        self.assertNotIn("direction",result)
        self.assertEqual(normalize([{**D,"box":[0,0,float("nan"),1]}]),[])
    def test_stale_and_failure(self):
        self.assertFalse(fresh(1,2))
        self.assertFalse(fresh(3,2))
        self.assertEqual(observe(lambda f:[D],None,0,lambda:1)[0],"stale_before_inference")
        times=iter([0.,0.,1.,1.])
        result=observe(lambda f:[D],None,0,lambda:next(times))
        self.assertEqual(result[:2],("stale_after_inference",[]))
        def bad(f): raise RuntimeError("test")
        self.assertEqual(observe(bad,None,0,lambda:0.)[:2],("inference_failed",[]))
    def test_latest_camera_failure_clears_frame(self):
        cap=FakeCamera()
        reader=LatestCamera(cap)
        reader.start()
        self.assertTrue(cap.ready.wait(1))
        status,frame=reader.snapshot()
        self.assertEqual(status,"ok")
        self.assertEqual(frame[0],5)
        reader.thread.join(1)
        self.assertEqual(reader.snapshot(),("camera_read_failed",None))
        reader.close()
        self.assertTrue(cap.released)
    def test_rgb_to_existing_yolo_decoder(self):
        import io
        import numpy as np
        from PIL import Image
        from types import SimpleNamespace
        from unittest.mock import patch
        from native_detector import LABELS
        class Session:
            def __init__(self,*args,**kwargs): pass
            def get_modelmeta(self): return SimpleNamespace(custom_metadata_map={"names":str(dict(enumerate(LABELS)))})
            def get_inputs(self): return [SimpleNamespace(name="images",shape=[1,3,320,320])]
            def get_outputs(self): return [SimpleNamespace(shape=[1,84,1])]
            def run(self,outputs,inputs):
                tensor=inputs["images"]
                assert tensor.shape==(1,3,320,320) and tensor.dtype==np.float32
                raw=np.zeros((1,84,1),dtype=np.float32)
                raw[0,:4,0]=[80,160,64,64]
                raw[0,4,0]=.9
                return [raw]
        def encode(ext,frame):
            buf=io.BytesIO()
            Image.fromarray(frame).save(buf,format="PNG")
            return True,np.frombuffer(buf.getvalue(),dtype=np.uint8)
        fake_cv=SimpleNamespace(imencode=encode)
        fake_ort=SimpleNamespace(SessionOptions=SimpleNamespace,InferenceSession=Session)
        with patch.dict(sys.modules,{"cv2":fake_cv,"onnxruntime":fake_ort}):
            infer=make_inference(Path("fake.onnx"))
            result=normalize(infer(np.zeros((320,320,3),dtype=np.uint8)))
            self.assertEqual(result[0]["label"],"person")
            self.assertEqual(result[0]["image_side"],"left")
            self.assertIsNone(result[0]["distance_m"])
            class Wrong(Session):
                def get_outputs(self): return [SimpleNamespace(shape=[1,33,1])]
            fake_ort.InferenceSession=Wrong
            with self.assertRaises(ValueError): make_inference(Path("simulator.onnx"))
    def test_validation_counts_missing_and_failed(self):
        rows=[{"type":"session","mode":"offline_video","source_video_sha256":"abc"},
              {"type":"frame","frame_id":1,"status":"ok","receipt_to_result_ms":20,"detections":[D,D]},
              {"type":"frame","frame_id":2,"status":"inference_failed","detections":[D]}]
        truth={"video_sha256":"abc","frames":[{"frame_id":1,"objects":[D]},
              {"frame_id":2,"objects":[D]},{"frame_id":3,"objects":[D]}]}
        result=evaluate(rows,truth)
        self.assertEqual(result["overall"],{"tp":1,"fp":1,"fn":2,"precision":.5,"recall":1/3})
        self.assertEqual(result["missing_annotated_frames"],1)
        self.assertEqual(result["failed_annotated_frames"],1)
        self.assertFalse(result["real_world_safety_validated"])
        with self.assertRaises(ValueError): evaluate(rows,{**truth,"video_sha256":"wrong"})

if __name__=="__main__": unittest.main()
