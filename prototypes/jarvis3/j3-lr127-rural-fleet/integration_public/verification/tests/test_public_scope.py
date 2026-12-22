"""Reject namespace substitutions, private row fields, stale source authority, and symlinks."""
from copy import deepcopy
from pathlib import Path
import json
import sys
import tempfile
import unittest
root=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(root))
sys.path.insert(0,str(root/"verification"))
from stage_public import PAINT,registry as authored_registry
from verify import Held,checked_manifest,registry
from asset_verify import digest,safe

class PublicScope(unittest.TestCase):
    def reference(self):
        return authored_registry(dict.fromkeys(PAINT,"#667788"))["instances"]
    def test_new_fictional_ids_only(self):
        rows=self.reference()
        self.assertEqual(len(registry(rows)[0]),24)
        for edit in (
            {"instance_id":"demo00"},
            {"assignment":{"account_id":"untrusted"}},
            {"position_xz_m":[302.0,610.0]},
            {"fictional_plate":"DEMO-CUSTOM-999"},
            {"scope":"source_reference"},
        ):
            with self.subTest(edit=list(edit)), self.assertRaises(Held):
                candidate=deepcopy(rows)
                candidate[0].update(edit)
                registry(candidate)

    def test_runtimes_only(self):
        for p in ("../x","/a","res://world","a/../b","a//b"):
            with self.subTest(p=p),self.assertRaises(Held):
                safe(p)
        with tempfile.TemporaryDirectory(prefix="public-yard-unit-") as t:
            d=Path(t)
            paths={}
            entries=[]
            roles=["registry","adapter","art_manifest","powertrain","chassis","condition"]
            for role in roles:
                n="runtime/"+role+(".gd" if role in roles[3:]+["adapter"] else ".json")
                f=d/n
                f.parent.mkdir(parents=True,exist_ok=True)
                f.write_text(role)
                paths[role]=n
                entries.append({"path":n,"role":role,"sha256":digest(f.read_bytes())})
            m={"schema":"orom.lr127.integration-verification/1","scope":"detached_isolated_candidate",
               "stock_authority":False,"device_authority":False,"physics_hz":60,"files":entries,
               **{role+"_path":paths[role] for role in roles[:3]}}
            manifest=d/"m.json"
            def test(value):
                manifest.write_text(json.dumps(value))
                return checked_manifest(manifest)
            self.assertTrue(test(m)[1])
            with self.assertRaisesRegex(Held,"stock/device"):
                test(dict(m,stock_authority=True))
            with self.assertRaisesRegex(Held,"role mismatch"):
                test(dict(m,adapter_path=paths["powertrain"]))
            n=d/paths["condition"]
            n.unlink()
            n.symlink_to(d/paths["chassis"])
            with self.assertRaisesRegex(Held,"symlink"):
                test(m)

if __name__=="__main__":
    unittest.main()
