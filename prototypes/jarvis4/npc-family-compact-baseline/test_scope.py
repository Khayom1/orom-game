import json
import re
import unittest
from pathlib import Path

class Scope(unittest.TestCase):
    def setUp(self):
        self.d=json.loads(Path(__file__).with_name("fictional-roster-queue.json").read_text(encoding="utf-8"))

    def test_only_fictional_ids_and_age_group(self):
        rows=self.d["rows"]
        self.assertEqual(len(rows),159)
        self.assertEqual(len({r["household_id"] for r in rows}),40)
        self.assertEqual(len({r["actor_id"] for r in rows}),159)
        self.assertEqual(rows,sorted(rows,key=lambda r:r["actor_id"]))
        for row in rows:
            self.assertEqual(set(row),{"actor_id","household_id","age_band"})
            self.assertRegex(row["actor_id"],r"^[a-z0-9_]+$")
            self.assertRegex(row["household_id"],r"^[a-z0-9_]+$")
            self.assertIn(row["age_band"],["child","adolescent","adult","elder"])
        blob="".join(f'{r["actor_id"]}\t{r["household_id"]}\t{r["age_band"]}\n' for r in rows).encode("ascii")
        h=14695981039346656037
        for v in blob:
            h=((h^v)*1099511628211)&((1<<64)-1)
        self.assertEqual(f"{h:016x}","842e349cb4c745fb")

    def test_not_production_completion(self):
        self.assertEqual(self.d["status"],"SOURCE_IDENTITY_QUEUE_ONLY")
        self.assertEqual(self.d["scope"],"fictional_npc_identity_only")
        self.assertEqual(self.d["counts"],{"households":40,"roster_residents":159,
                         "completed_approved_models":0,"integrated_models":0,"device_verified_models":0})
if __name__=="__main__":unittest.main()
