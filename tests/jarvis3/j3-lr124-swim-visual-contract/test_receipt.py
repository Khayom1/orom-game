"""Fast, offline evidence and no-rights checks for the detached visual proof."""
import copy
import json
from pathlib import Path
import sys
import unittest

sys.path.insert(0,str(Path(__file__).resolve().parent))
import replay


class Receipt(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.r = json.loads((replay.DOCS/"receipt.json").read_text(encoding="utf-8"))
        cls.svg = (replay.DOCS/"trace.svg").read_bytes()

    def test_receipt(self):
        replay.validate(self.r,self.svg)

    def test_scope(self):
        for field,bad in [("j2_author_executed",True),("native_runs",1),("j2_packet_files",12),
                          ("scope","native authority enabled"),("c5_human_commit","0"*40),("j2_commit","0"*40),
                          ("reciprocal_ledger","0"*40),("j2_peer",{"holds":0})]:
            with self.subTest(field=field),self.assertRaises(ValueError):
                replay.validate(dict(self.r,**{field:bad}),self.svg)

    def test_evidence(self):
        for field,bad in [("raw_admissions",1),("raw_property_reads",1),("labels",4),("holds",0),
                          ("false_rights_checks",404),("trace_values",201),("trace_head_min_um",0),
                          ("verdict_sha256","0"*64),("coordinates",{})]:
            row = copy.deepcopy(self.r)
            row["native"][field] = bad
            with self.subTest(field=field),self.assertRaises(ValueError):
                replay.validate(row,self.svg)

    def test_plot(self):
        with self.assertRaises(ValueError):
            replay.validate(self.r,self.svg+b" ")


if __name__ == "__main__":
    unittest.main()
