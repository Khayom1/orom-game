"""Mutation tests for source/trim, year/market, method and LR127 custody joins."""
from copy import deepcopy
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest import TestCase, main

from evidence_data import C, D, N, S, PIN, encode, report
from verify_evidence import decode, run, verify_data, verify_release

HERE=Path(__file__).resolve().parent
PUBLIC=HERE.parents[1]/"lr127/integration_public/candidate02"

class EvidenceTests(TestCase):
 def assertRejected(self, mutate):
  x=deepcopy(report())
  mutate(x)
  with self.assertRaises((ValueError,KeyError,TypeError)): verify_data(x)
 def obs(self,x,m,k,n=0):
  return x["models"][m]["claims"][k][n]
 def test_exact_rebuild_and_readonly_native_release(self):
  r=run(HERE/"trim-evidence.json",PUBLIC)
  self.assertEqual(encode(r),(HERE/"native-reconcile-receipt.json").read_bytes())
  self.assertEqual(len(r["released_native_calibration_readonly"]),4)
  self.assertEqual(r["exact_trim_authenticity_overall"],"HOLD")
 def test_wrong_year_source(self):
  self.assertRejected(lambda x:x["sources"]["niva19"].update(publication_year=2018))
 def test_market_mismatch(self):
  self.assertRejected(lambda x:x["sources"]["niva19"].update(market="SE"))
 def test_secondary_cannot_be_promoted_to_primary(self):
  self.assertRejected(lambda x:self.obs(x,C,"engine_power").update(applicability="exact_trim_year"))
 def test_wrong_model_source(self):
  self.assertRejected(lambda x:self.obs(x,N,"empty_mass").update(source="album98"))
 def test_trim_swap(self):
  self.assertRejected(lambda x:x["models"][D].update(trim_id="vaz21104_2004_ru_21124_mt5"))
 def test_unknown_can_never_hold_a_value(self):
  self.assertRejected(lambda x:self.obs(x,C,"zero_to_100").update(value=16))
 def test_static_not_rolling(self):
  self.assertRejected(lambda x:self.obs(x,N,"static_laden_tire_radius").update(condition_kind="effective_rolling_tire_radius"))
 def test_factory_half_width_join_cannot_erase_historical_variance(self):
  self.assertRejected(lambda x:self.obs(x,D,"track_nominal").update(value=[1410,1380]))
 def test_catalyst_is_named_loaded_point_not_generic(self):
  self.assertRejected(lambda x:self.obs(x,C,"laden_clearance_points")["value"].update(catalyst=150))
 def test_full_mass_distribution_is_not_an_axle_cap(self):
  self.assertRejected(lambda x:self.obs(x,S,"gross_axles").update(condition_kind="individual_axle_cap"))
 def test_four_speed_cannot_be_given_fifth(self):
  self.assertRejected(lambda x:self.obs(x,S,"gear_ratios")["value"].append(.82))
 def test_final_drive_and_transfer_separate(self):
  self.assertRejected(lambda x:self.obs(x,N,"final_drive").update(condition_kind="high_transfer_reduction"))
 def test_swapping_old_suv_grades(self):
  self.assertRejected(lambda x:self.obs(x,N,"fuel_combined").update(condition_kind="historic_steady_80"))
 def test_source_identity_never_a_guess(self):
  self.assertRejected(lambda x:x["sources"]["niva19"].update(source_sha256="0"*64))
 def test_non_finite_measurement_operand(self):
  self.assertRejected(lambda x:self.obs(x,N,"engine_power").update(value=float("inf")))
 def test_duplicate_json_member_and_nan(self):
  for s in (b'{"a":1,"a":2}',b'{"c":NaN}'):
   with self.assertRaises(ValueError): decode(s)
 def test_changed_exact_public_metadata_rejected(self):
  # Copy only four permitted files to the lane scratch area; no writes to release.
  with TemporaryDirectory(dir=HERE,prefix=".audit-") as d:
   stage=Path(d)
   for n in PIN:
    p=stage/n
    p.parent.mkdir(exist_ok=True,parents=True)
    p.write_bytes((PUBLIC/n).read_bytes())
   a=stage/"generated/manifest.json"
   a.write_bytes(a.read_bytes()+b" ")
   with self.assertRaises(ValueError): verify_release(stage,report())

if __name__=="__main__":
 main()
