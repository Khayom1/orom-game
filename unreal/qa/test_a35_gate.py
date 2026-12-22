from pathlib import Path
import tempfile
import unittest
from a35_gate import evaluate, read_frames

def evidence():
    return dict(model="SM-A356E",source="physical_device",rhi="Vulkan",shading_path="MobileForward",
                mode="single_high",screen_percentage=100,dynamic_resolution=False,surface_px=[2340,1080],
                scene_min_px=[2340,1080],scene_max_px=[2340,1080],warmup_seconds=180,
                android_thermal_status=[1]*15,crashes=0,scenes=["panj_market","panj_approach","return_to_market"])

class Gate(unittest.TestCase):
    def test_pass_warm_40(self):
        self.assertTrue(evaluate(evidence(), [25.]*36000)["accepted"])

    def test_fail_dynamic_resolution(self):
        actual=evidence()
        actual.update(dynamic_resolution=True,scene_min_px=[1920,886])
        self.assertFalse(evaluate(actual,[23.]*40000)["accepted"])

    def test_fail_thermal_even_with_good_fps(self):
        actual=evidence();actual["android_thermal_status"][-1]=3
        self.assertTrue(any("severe" in s for s in evaluate(actual,[25.]*36000)["failures"]))

    def test_fail_local_stalls_despite_good_mean(self):
        f=[25.]*36000;f[4000:4120]=[60.]*120
        result=evaluate(evidence(),f)
        self.assertGreater(result["mean_fps"],30)
        self.assertTrue(any("window" in s for s in result["failures"]))

    def test_reject_missing_coverage_and_preserve_first_frame(self):
        actual=evidence();actual["scenes"]=[]
        self.assertFalse(evaluate(actual,[25.]*36000)["accepted"])
        with tempfile.TemporaryDirectory() as d:
            f=Path(d)/"trace.csv";f.write_text("FrameTime,RenderThreadTime\n22.2,15\n45.8,19\n[BuildVersion],local\n")
            self.assertEqual(read_frames(f,"FrameTime"),[22.2,45.8])

    def test_reject_nan(self):
        with tempfile.TemporaryDirectory() as d:
            f=Path(d)/"bad.csv";f.write_text("FrameTime\n25\nnan\n")
            with self.assertRaises(ValueError):
                read_frames(f,"FrameTime")

if __name__=="__main__":
    unittest.main()
