"""Audit exact archived comparison and its deliberately non-authoritative output."""
from copy import deepcopy
import json
from pathlib import Path
import unittest
import replay_matrix as matrix
import preflight as p

class ReadOnlyContractTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.report=json.loads((p.DOCS/"receipt.json").read_bytes())
        cls.context=cls.report["archive"]

    def evaluate(self,update=None):
        x=p.request_for(self.context)
        if update:
            update(x)
        return p.inspect(matrix.encoded(x),self.context)

    def test_exact_source_and_stage_manifest(self):
        m=p.manifest((p.DOCS/"contract-manifest.json").read_bytes())
        self.assertEqual(m["permissions"],p.NO_AUTH)
        self.assertEqual(self.report["manifest_sha256"],p.MANIFEST_SHA256)
        self.assertEqual(self.report["checker_source_sha256"],p.sha((p.SRC/"preflight.py").read_bytes()))
        self.assertEqual(self.report["matrix_source_sha256"],p.sha(Path(matrix.__file__).read_bytes()))
        self.assertEqual(m["admitted_operation"],p.OP)
        for field,v in p.NO_AUTH.items():
            self.assertIs(self.report[field],v)

    def test_public_case_count_and_hold_exact(self):
        r=self.report
        self.assertEqual(r["public_cli_cases"],46)
        self.assertEqual(r["holds"],45)
        expected={k:dict(status=s,reason=m,exit_code=0 if s=="READ_ONLY_SYNTHETIC_OVERLAP" else 2)
                  for k,_,s,m in matrix.vectors(self.context)}
        self.assertEqual(r["cases"],expected)

    def test_matching_archive_readback_is_non_authoritative(self):
        x=self.evaluate()
        self.assertEqual(x["status"],"READ_ONLY_SYNTHETIC_OVERLAP")
        self.assertEqual(x["observed_fields"],["schema_version","vehicle_id","components"])
        self.assertEqual(x["archive_vehicle_id"],"lr122:fixture-alpha")
        self.assertEqual(x["domain_join"],"HOLD_NO_CUSTODIAN_MAPPING")
        for key in p.NO_AUTH:
            self.assertIs(x[key],False)

    def test_consumer_outputs_only_share_observable_fields(self):
        x=self.context
        self.assertIn("last_sample_id",x["untested_or_defaulted_by_pure_model"])
        self.assertIn("fuel_ml",x["not_exposed_by_workshop_vehicle_view"])
        self.assertNotIn("odometer_m",x["observed_consumer_interface_fields"])
        self.assertEqual(self.report["consumer_recheck"]["one_basis_point_change_denied"],"OBSERVABLE_CONSUMER_VIEWS_DISAGREE")

    def test_archived_battery_quantity_not_current_inventory(self):
        x=self.evaluate()
        self.assertFalse(x["stock_or_current_parts_proved"])
        self.assertFalse(x["current_storage_or_ownership_proved"])
        self.assertNotIn("stock",x)

    def test_same_two_retagged_ids_hold(self):
        def change(x):
            x["condition_vehicle_id"]=x["workshop_vehicle_id"]="lr122:bridge-01"
        self.assertEqual(self.evaluate(change)["reason"],"IDENTITY_NOT_PINNED_TO_ARCHIVE")

    def test_claiming_permission_does_not_turn_read_into_write(self):
        x=self.evaluate(lambda d:d.update(authority={"permit":True}))
        self.assertEqual(x["status"],"HOLD")
        self.assertFalse(x["writer_admitted"])
        self.assertEqual(x["reason"],"FABRICATED_OR_OUT_OF_SCOPE_PERMIT")

    def test_real_alias_not_admitted_even_with_valid_hashes(self):
        x=self.evaluate(lambda d:d.update(identity_aliases=[{"from":"lr122:bridge-01","to":"lr122:fixture-alpha"}]))
        self.assertEqual(x["reason"],"IDENTITY_ALIAS_NOT_AUTHORIZED")

    def test_incomplete_version_cannot_default(self):
        x=self.evaluate(lambda d:d["versions"].pop("workshop_generation"))
        self.assertEqual(x["reason"],"MISSING_EXACT_ARCHIVE_VERSIONS")

    def test_manifest_cannot_mint_writer(self):
        raw=(p.DOCS/"contract-manifest.json").read_bytes()
        m=json.loads(raw)
        m["permissions"]["writer_admitted"]=True
        with self.assertRaisesRegex(p.Hold,"MANIFEST_NOT_EXACT"):
            p.manifest(matrix.encoded(m))


if __name__=="__main__":
    unittest.main()
