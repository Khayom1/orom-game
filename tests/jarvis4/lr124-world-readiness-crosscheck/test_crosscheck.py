import copy
from contextlib import redirect_stderr, redirect_stdout
import importlib.util
import io
import json
from pathlib import Path
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[3]
PATH = ROOT / "prototypes/jarvis4/lr124-world-readiness-crosscheck/world_crosscheck.py"
SPEC = importlib.util.spec_from_file_location("world_crosscheck", PATH)
check = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(check)


class DownstreamJoinTests(unittest.TestCase):
    def setUp(self):
        self.recs = check.read_receipts(check.DIR)

    def reject(self, detail):
        with self.assertRaisesRegex(check.Rejected, detail):
            check.join(self.recs)

    def world(self, name="world_source_consistent_no_seat"):
        return self.recs["world-source"]["evidence_outputs"][name]

    def test_frozen_axes_join_but_all_native_paths_stay_held(self):
        r = check.join(self.recs)
        self.assertEqual(r["result"], "FROZEN_SOURCE_AXES_CONSISTENT__NATIVE_HELD")
        self.assertFalse(r["runtime_authority_granted"])
        self.assertEqual(len(r["receipt_subjects"]), 7)
        self.assertEqual(r["source_join"]["mandatory_paths"], check.MANDATORY)
        gates = r["separate_blockers"]
        self.assertEqual(gates["stock_startup_and_integration"], "HOLD")
        self.assertEqual(gates["detached_playable_new_and_lease"], "HOLD")
        self.assertEqual(gates["continue"], "TERMINAL_HOLD_IN_NEW_ONLY_SOURCE")
        self.assertEqual(gates["world_owner_seat"], "NOT_VERIFIED")
        self.assertEqual(gates["exact_engine_runtime"], "NOT_RUN")

    def test_no_mutation_and_assembly_proof_is_scoped(self):
        old = copy.deepcopy(self.recs)
        r = check.join(self.recs)
        self.assertEqual(old, self.recs)
        joined = r["source_join"]
        self.assertEqual(joined["public_stock"]["entry"], check.STOCK_SCENE)
        self.assertEqual(joined["detached_new"]["opt_in_entry"], check.NEW_SCENE)
        self.assertNotEqual(joined["public_stock"]["tree"], joined["detached_new"]["assembly_tree"])
        self.assertTrue(joined["detached_new"]["source_assembly_replayed"])
        self.assertEqual(joined["actual_payloads_read"], 0)
        self.assertTrue(joined["these_five_are_not_a_complete_runtime_dependency_inventory"])

    def test_mandatory_set_cannot_borrow_optional_arms(self):
        self.recs["shape-source"]["startup_main_missing_code_2"][-1] = check.OPTIONAL_ARMS
        self.reject("startup_main_missing_code_2")
        self.recs["shape-source"]["startup_main_missing_code_2"] = check.MANDATORY.copy()
        self.recs["new-source"]["optional_missing_for_visuals"].append("res://" + check.MANDATORY[-1])
        self.reject("optional_missing_for_visuals")

    def test_partial_reorder_and_duplicate_mandatory_roles_are_not_cross_bundle_match(self):
        for paths in [check.MANDATORY[:-1], check.MANDATORY[::-1], check.MANDATORY[:-1] + [check.MANDATORY[0]]]:
            self.recs["shape-peer"]["source_witness"]["required_outputs"] = paths
            self.reject("required_outputs")

    def test_five_names_do_not_supply_bytes(self):
        self.world()["required_assets_present_in_exact_public_stock_tree"] = 5
        self.reject("required_assets_present_in_exact_public_stock_tree")
        self.world()["required_assets_present_in_exact_public_stock_tree"] = 0
        self.recs["shape-peer"]["real_generated_outputs_admitted"] = 5
        self.reject("real_generated_outputs_admitted")

    def test_structurally_complete_seat_cannot_masquerade_as_attested(self):
        fake = self.world("structurally_complete_fictional_seat_still_held")
        fake["verified_seat_signature"] = "f" * 64
        self.reject("verified_seat_signature")
        fake["verified_seat_signature"] = None
        fake["native_authority"] = True
        self.reject("native_authority")

    def test_source_and_independent_topology_are_bound(self):
        self.recs["world-peer"]["topology"] = "e" * 64
        self.reject("independent world hold: unexpected topology")

    def test_world_and_shape_cannot_use_sibling_stock_head_or_tree(self):
        self.recs["shape-source"]["source_commit"] = check.NEW_HEAD
        self.reject("unexpected source_commit")
        self.recs["shape-source"]["source_commit"] = check.STOCK[0]
        self.recs["shape-peer"]["public_tree"] = check.FROZEN_TREES[check.WORLD_HEAD]
        self.reject("unexpected public_tree")

    def test_detached_assembly_cannot_be_joined_as_stock_or_another_proof(self):
        self.recs["new-source"]["stage_tree"] = check.STOCK[1]
        self.reject("public stock tree")
        self.recs["new-source"]["stage_tree"] = self.recs["new-source"]["source_tests"]["stage_tree"]
        self.recs["new-peer"]["physical"]["tree"] = check.FROZEN_TREES[check.NEW_HEAD]
        self.reject("New peer source assembly subject")

    def test_new_opt_in_route_cannot_be_promoted_to_default_stock(self):
        self.recs["new-source"]["explicit_opt_in_desktop_scene"] = check.STOCK_SCENE
        self.reject("explicit_opt_in_desktop_scene")
        self.recs["new-source"]["explicit_opt_in_desktop_scene"] = check.NEW_SCENE
        self.recs["new-source"]["default_entry_changed"] = True
        self.reject("default_entry_changed")

    def test_source_new_does_not_supply_continue_or_checkpoint_write(self):
        self.recs["new-source"]["holds"]["native_prevalidated_continue"]["status"] = "PASS"
        self.reject("New hold")
        self.recs["new-source"]["holds"]["native_prevalidated_continue"]["status"] = "HOLD"
        self.recs["new-source"]["managed_writer_admitted"] = True
        self.reject("managed_writer_admitted")
        self.recs["new-source"]["managed_writer_admitted"] = False
        self.recs["new-peer"]["app_source"]["continue_terminal_held_no_witness_issued"] = False
        self.reject("Continue barrier")

    def test_physical_source_reassembly_does_not_prove_engine_runtime(self):
        self.assertTrue(self.recs["new-peer"]["physical"]["physical_replayed"])
        self.recs["new-peer"]["engine_executed"] = True
        self.reject("unexpected engine_executed")
        self.recs["new-peer"]["engine_executed"] = 0
        self.reject("unexpected engine_executed")

    def test_offline_shape_checks_do_not_substitute_for_hydration(self):
        self.recs["shape-peer"]["results"]["matching_header_is_not_material_role_pixel_identity"] = "SKIP"
        self.reject("non-substitution witness")
        self.recs["shape-peer"]["results"]["matching_header_is_not_material_role_pixel_identity"] = "PASS"
        self.recs["shape-source"]["real_output_bytes_verified"] = True
        self.reject("real_output_bytes_verified")

    def test_hypothetical_cc0_lineage_and_placeholder_outputs_stay_inert(self):
        self.recs["shape-cc0"]["is_original_current_90_recovery"] = True
        self.reject("is_original_current_90_recovery")
        self.recs["shape-cc0"]["is_original_current_90_recovery"] = False
        self.recs["shape-cc0"]["assets"][0]["outputs"][check.MANDATORY[0]]["bytes"] = 0
        self.reject("unbuilt CC0 slot")

    def test_noninteger_absence_and_missing_axis_fail(self):
        self.recs["world-peer"]["tracked_assets"] = False
        self.reject("tracked_assets")
        self.recs.pop("shape-cc0")
        self.reject("missing or extra")

    def test_known_receipt_reader_never_opens_asset_paths_and_holds_changed_bytes(self):
        raw = (check.DIR / "world-source.json").read_bytes()
        provider = io.BytesIO(raw[:-1] + b" ")
        records_read = []

        def lookup(path, flags, **kwargs):
            records_read.append(path)
            return 7

        with (
            patch.object(check.os, "open", side_effect=lookup),
            patch.object(check.os, "close"),
            patch.object(check.os, "fdopen", return_value=provider),
            patch.object(check.os, "fstat", return_value=type("S", (), {"st_mode": 0o100644})()),
            patch.object(provider, "fileno", return_value=7),
        ):
            with self.assertRaisesRegex(check.Rejected, "receipt SHA-256 changed"):
                check.read_receipts(check.DIR)
        self.assertEqual(records_read, [check.DIR, "world-source.json"])

    def test_cli_valid_but_held_exits_two_only_if_native_is_required(self):
        with redirect_stdout(io.StringIO()) as out:
            self.assertEqual(check.main(["--require-native"]), 2)
        self.assertFalse(json.loads(out.getvalue())["runtime_authority_granted"])
        with redirect_stdout(io.StringIO()) as normal:
            self.assertEqual(check.main([]), 0)
        self.assertEqual(out.getvalue(), normal.getvalue())
        with redirect_stdout(io.StringIO()) as invalid, redirect_stderr(io.StringIO()):
            self.assertEqual(check.main(["--receipts", str(check.DIR / "wrong")]), 1)
        self.assertEqual(invalid.getvalue(), "")


if __name__ == "__main__":
    unittest.main()
