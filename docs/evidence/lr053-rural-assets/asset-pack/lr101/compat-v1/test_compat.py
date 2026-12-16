#!/usr/bin/env python3
"""Synthetic controls over the exact public #90 comparator and real six J2 Git deltas."""
import argparse
import copy
import json
import os
import runpy
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).absolute().parent
C = runpy.run_path(str(HERE / "check_compat.py"))
CHALLENGE = "d6" * 32


def ctl(condition, message):
    if not condition:
        raise ValueError(message)


def cli(*args):
    return subprocess.run([sys.executable, "-I", "-B", str(HERE/"check_compat.py"), *map(str, args)],
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False, timeout=90)


def git(destination, *args, stdin=None, more_env=None):
    env = {**os.environ,
           "GIT_AUTHOR_NAME": "LR101 synthetic fixture",
           "GIT_AUTHOR_EMAIL": "synthetic@example.invalid",
           "GIT_COMMITTER_NAME": "LR101 synthetic fixture",
           "GIT_COMMITTER_EMAIL": "synthetic@example.invalid",
           "GIT_AUTHOR_DATE": "2001-01-01T00:00:00+00:00",
           "GIT_COMMITTER_DATE": "2001-01-01T00:00:00+00:00",
           "LC_ALL": "C", **(more_env or {})}
    return subprocess.run(["git", "--git-dir="+str(destination), *args], input=stdin, env=env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=True, timeout=30).stdout


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--j2-git-dir", type=Path, required=True)
    p.add_argument("--public-git-dir", type=Path, required=True)
    p.add_argument("--scratch", type=Path, required=True,
                   help="existing disposable parent directory for synthetic fixture only")
    a = p.parse_args()
    j2 = C["Git"](a.j2_git_dir)
    j1 = C["Git"](a.public_git_dir)
    real = C["load_lock"](j2)
    public, compare = C["public_snapshot"](j1, j2, real)
    readback_path = ["--j2-git-dir", a.j2_git_dir]
    historical_cli = cli(*readback_path, "--j1-git-dir", a.public_git_dir, "historical")
    inventory_cli = cli(*readback_path, "inventory")
    no_receipt_cli = cli(*readback_path, "check")
    historical = json.loads(historical_cli.stdout)
    inventory = json.loads(inventory_cli.stdout)
    ctl(historical_cli.returncode == inventory_cli.returncode == 0 and no_receipt_cli.returncode == 2
        and not no_receipt_cli.stdout and historical["state"] == "HOLD_HISTORICAL_PUBLIC_COMPARISON_ONLY"
        and inventory["state"] == "HOLD_NO_EXACT_CURRENT_J1_RECEIPT"
        and historical["public_historical_snapshot"] == public and not historical["current_native_runtime_certificate"],
        "public comparator and absence hold must be independently visible")
    ctl(real["package_files"] == 46 and real["package_bytes"] == 575822, "six published deltas")
    ctl(public["tracked_paths"] == 812 and public["motion"]["dry_capsule_apex_above_launch_y_um"] == 2_690_000
        and public["motion"]["continuous_capsule_apex_above_launch_y_um"] == 2_642_500
        and public["motion"]["apex_ticks_after_takeoff"] == [19, 20], "exact discrete source model readback")
    refusals, positives = {}, {}
    with tempfile.TemporaryDirectory(prefix="lr101-synthetic-", dir=a.scratch) as tmp:
        scratch = Path(tmp)
        repo = scratch / "candidate.git"
        git(repo, "init", "--bare")
        (repo/"objects/info/alternates").write_text(
            "\n".join(str(x.resolve()/"objects") for x in [a.public_git_dir, a.j2_git_dir]) + "\n")
        mode = "100644"
        h = C["PUBLIC"]
        historical_tree = C["PUBLIC_TREE"]
        g = C["Git"](repo)

        def obj(raw):
            return git(repo, "hash-object", "-w", "--stdin", stdin=raw).decode().strip()

        marker = ("docs/evidence/lr101-synthetic-not-a-j1-receipt.txt", mode,
                  obj(b"ONLY a synthetic untrusted source fixture.\n"))
        ppath = "game/player.gd"
        raw = j1.obj("blob", public["source_groups"]["player_motion"][ppath]["git_blob"])
        oldcapsule = compare["distinct_historical_shop_capsule_input"]
        public_index = j1.index(historical_tree)
        need_abspath = repo / "staging-index"

        def tree(updates):
            if need_abspath.exists():
                need_abspath.unlink()
            idx = {"GIT_INDEX_FILE": str(need_abspath)}
            git(repo, "read-tree", historical_tree, more_env=idx)
            lines = b"".join((access + " " + oid + "\t" + path).encode() + b"\0"
                             for path, access, oid in updates)
            if lines:
                git(repo, "update-index", "-z", "--index-info", stdin=lines, more_env=idx)
            return git(repo, "write-tree", more_env=idx).decode().strip()

        def commit(t, label, *parents):
            opts = [arg for parent in parents for arg in ("-p", parent)]
            return git(repo, "commit-tree", t, *opts, stdin=(label+"\n").encode()).decode().strip()

        def fixture(updates=(), name="synthetic-draft", parents=(h,)):
            t = tree([marker, *updates])
            return commit(t, name, *parents), t

        synthetic_engine = scratch / "synthetic-linux.x86_64"
        engine_header = b"\x7fELF\x02\x01\x01" + b"\0"*9 + struct.pack("<HHI", 3, 62, 1)
        synthetic_engine.write_bytes((engine_header + b"CONTROL ONLY, NOT GODOT OR AN EXECUTABLE").ljust(128, b"\0"))
        engine = C["engine_identity"](synthetic_engine)
        pin = real["packages_inventory_sha256"]
        b, bt = fixture()

        def draft(commit_id, tree_id):
            return C["receipt_template"](C["snapshot"](g, commit_id, tree_id, real),
                                         pin, CHALLENGE, engine)

        baseline_receipt = draft(b, bt)

        def run(receipt=baseline_receipt, commit_id=b, tree_id=bt, challenge=CHALLENGE,
                trusted=None, engine_path=synthetic_engine, data=None):
            candidate = C["canonical"](receipt) if data is None else data
            receipt_hash = C["sha"](candidate) if trusted is None else trusted
            return C["candidate_check"](g, public, real, commit_id, tree_id, challenge,
                                        candidate, receipt_hash, engine_path)

        def positive(label, receipt, c=b, t=bt, state="EXACT_SOURCE_BOUND_NATIVE_HOLD"):
            out = run(receipt, c, t)
            ctl(out["state"] == state and not out["current_native_runtime_certificate"], label)
            positives[label] = out["state"]
            return out

        def reject(label, why, **kwargs):
            try:
                run(**kwargs)
            except (C["Hold"], OSError, ValueError) as problem:
                ctl(why in str(problem), label + " wrong refusal " + str(problem))
                refusals[label] = str(problem)
                return
            raise ValueError("unsafe acceptance: " + label)

        def mutated(key, value):
            row = copy.deepcopy(baseline_receipt)
            row[key] = value
            return row

        positive("synthetic_exact_descendant_source_only", baseline_receipt)
        additions = [(path, record["mode"], record["git_blob"])
                     for row in real["packages"].values() for path, record in row["files"].items()]
        school = [(path, record["mode"], record["git_blob"])
                  for path, record in real["packages"]["school_lod"]["files"].items()]
        cp, tp = fixture(additions)
        out = positive("synthetic_all_six_exact_source_packages", draft(cp, tp), cp, tp)
        ctl(set(out["candidate"]["lr097_source_packages"].values()) == {"exact_source_present"},
            "all exact evidence assets checked")
        cs, ts = fixture(school)
        out = positive("synthetic_one_complete_package_opt_in_source_only", draft(cs, ts), cs, ts)
        ctl(sum(v == "exact_source_present" for v in out["candidate"]["lr097_source_packages"].values()) == 1,
            "whole optional lane presence without activating any asset")
        context_path = "game/interaction.gd"
        item = public_index[context_path]
        altered_context = j1.obj("blob", item[1]) + b"\n# synthetic context identity drift\n"
        cx, tx = fixture([(context_path, mode, obj(altered_context))])
        out = positive("synthetic_changed_pickup_context_only_review_required", draft(cx, tx), cx, tx,
                       "EXACT_SOURCE_BOUND_CONTEXT_REVIEW_REQUIRED")
        ctl(out["changed_source_groups_vs_historical_90"] == ["pickup"], "pickup exactly distinguished")

        reject("untrusted_receipt_digest", "external trusted pin", trusted="ab"*32)
        reject("stale_challenge_even_if_receipt_hash_is_correct", "wrong current challenge", challenge="f3"*32)
        reject("wrong_six_package_inventory", "receipt fields differ",
               receipt=mutated("j2_inventory_sha256", "a3"*32))
        reject("impossible_jump_apex_claim", "receipt fields differ",
               receipt=mutated("candidate", {**baseline_receipt["candidate"],
                                             "motion": {**public["motion"], "dry_delta_apex_um": 14_000_000}}))
        reject("historical_continuous_apex_promoted_as_discrete", "receipt fields differ",
               receipt=mutated("candidate", {**baseline_receipt["candidate"],
                                             "motion": {**public["motion"],
                                                        "dry_capsule_apex_above_launch_y_um":
                                                        public["motion"]["continuous_capsule_apex_above_launch_y_um"]}}))
        reject("native_motion_scope_injection", "receipt fields differ",
               receipt=mutated("candidate", {**baseline_receipt["candidate"],
                                             "motion": {**public["motion"], "scope": "current-native-player-pass"}}))
        reject("save_hold_dropped", "receipt fields differ", receipt=mutated("native_device_and_save_holds", []))
        reject("candidate_claims_signed_apk", "receipt fields differ",
               receipt=mutated("current_native_runtime_certificate", True))
        reject("false_engine_version", "receipt fields differ",
               receipt=mutated("engine_report", {**baseline_receipt["engine_report"], "reported_version": "4.8"}))
        reject("same_data_different_projects", "receipt fields differ",
               receipt=mutated("repository", "other/orom-game"))
        reject("equivalent_but_noncanonical_receipt", "canonical JSON", data=C["canonical"](baseline_receipt)+b" ")
        reject("duplicate_json_field", "duplicate JSON field", data=b'{"scope":1,"scope":2}')
        reject("nonfinite_numeric_control", "non-finite JSON field", data=b'{"motion":NaN}')
        reject("historical_public_comparator_is_not_current", "historical", commit_id=h, tree_id=historical_tree)
        reject("private_tree_claim_cannot_substitute_current", "historical",
               tree_id=C["PRIVATE_HISTORICAL_TREE"])
        eq = commit(historical_tree, "Historical tree copied to new synthetic commit", h)
        reject("content_equivalent_recommit_of_public_historical_tree", "historical",
               commit_id=eq, tree_id=historical_tree)
        c2 = commit(bt, "Different commit same Git tree", h)
        reject("alternate_commit_same_tree_as_current", "externally selected current", commit_id=c2)
        reject("tree_mismatch", "externally selected current", tree_id=tp)
        reject("abbreviated_ref", "exact lowercase", commit_id=b[:9])
        reject("uppercase_digest", "exact lowercase", commit_id=b.upper())
        reject("candidate_unavailable_bytes", "unreadable exact Git object",
               commit_id="8e"*20,
               receipt=mutated("candidate", {**baseline_receipt["candidate"], "commit": "8e"*20}))
        reject("wrong_extra_native_file_picked_as_engine", "expected a Linux x86_64 ELF", engine_path=HERE/"source-lock.json")

        sibling = fixture(name="not J1 lineage", parents=())
        reject("wrong_first_parent_even_when_other_inputs_match", "not a descendant",
               receipt=draft(*sibling), commit_id=sibling[0], tree_id=sibling[1])
        secondary = commit(bt, "Public #90 only as second parent", sibling[0], h)
        reject("public_90_only_second_parent_is_not_identity", "not a descendant",
               receipt=draft(secondary, bt), commit_id=secondary)

        e = scratch/"other-linux.x86_64"
        e.write_bytes(synthetic_engine.read_bytes()[:-1]+b"\x01")
        reject("version_label_same_different_engine_bytes", "receipt fields differ", engine_path=e)
        e2 = scratch/"symlink-engine"
        e2.symlink_to(synthetic_engine)
        reject("symlink_engine", "must not be a symbolic link", engine_path=e2)
        e3 = scratch/"short-engine"
        e3.write_bytes(b"Engine hash is not runtime evidence")
        reject("short_nonengine", "file type or size", engine_path=e3)

        def altered_tree(label, why, updates):
            comm, t = fixture(updates, name=label)
            r = mutated("candidate", {**baseline_receipt["candidate"], "commit": comm, "tree": t})
            reject(label, why, receipt=r, commit_id=comm, tree_id=t)

        sp, sm, so = school[0]
        altered_tree("partial_school_package", "partial/alias/unexpected", school[:1])
        alternate = list(school)
        alternate[0] = (sp.replace("README.md", "readme.md"), sm, so)
        altered_tree("case_lookalike_path_equal_bytes", "partial/alias/unexpected", alternate)
        altered_tree("wrong_source_blob_even_with_same_paths", "byte/mode mismatch",
                     [(sp, sm, obj(b"plausible public evidence\n")), *school[1:]])
        altered_tree("same_bytes_wrong_mode", "byte/mode mismatch", [(sp, "100755", so), *school[1:]])
        altered_tree("unapproved_extra_file_in_source_package", "partial/alias/unexpected",
                     [*school, (str(Path(sp).parent/"copy.md"), sm, so)])
        altered_tree("file_shadows_source_directory", "candidate directory shadow",
                     [(str(Path(sp).parent), sm, so)])
        shared_ancestor = Path(sp).parent.parent
        target_blob = obj(b"../../outside-this-synthetic-tree-do-not-follow")
        ancestor_cases = (
            ("symlink_shadows_lane_ancestor", "candidate directory shadow",
             [(str(shared_ancestor), "120000", target_blob)]),
            ("regular_file_shadows_lane_ancestor", "candidate directory shadow",
             [(str(shared_ancestor), sm, so)]),
            ("symlink_shadows_shared_asset_pack_ancestor", "candidate directory shadow",
             [(str(shared_ancestor.parent), "120000", target_blob)]),
            ("case_alias_of_lane_ancestor_even_without_package", "candidate directory alias",
             [(str(shared_ancestor.with_name(shared_ancestor.name.upper())/"other-lane"/"marker.txt"), sm, so)]),
            ("case_alias_of_shared_ancestor_even_without_package", "candidate directory alias",
             [(str(shared_ancestor.parent.with_name("Asset-Pack")/"another-lane"/"marker.txt"), sm, so)]),
        )
        for name, reason, updates in ancestor_cases:
            altered_tree(name, reason, updates)
        neighboring_c, neighboring_t = fixture(
            [(str(shared_ancestor/"other-lane"/"marker.txt"), sm, so)], name="canonical neighboring namespace")
        neighbor = positive("canonical_ancestors_and_unrelated_siblings_accepted",
                            draft(neighboring_c, neighboring_t), neighboring_c, neighboring_t)
        ctl(set(neighbor["candidate"]["lr097_source_packages"].values()) == {"absent"},
            "canonical existing directory does not force a package present")
        altered_tree("same_player_blob_at_different_path", "missing exact path: game/player.gd",
                     [(ppath, "0", C["ZERO"]), ("game/player-retained.gd", mode, public_index[ppath][1])])
        comm, t = fixture([(ppath, mode, obj(raw+b"\n# cosmetically equivalent synthetic edit\n"))])
        reject("cosmetic_player_change_cannot_use_old_motion_receipt", "incompatible changed engine/player",
               receipt=draft(comm, t), commit_id=comm, tree_id=t)
        comm, t = fixture([(ppath, mode, obj(raw.replace(b"JUMP_SPEED := 5.7", b"JUMP_SPEED := 6.0")))])
        reject("different_dry_jump_with_coherent_new_receipt", "incompatible changed engine/player",
               receipt=draft(comm, t), commit_id=comm, tree_id=t)
        comm, t = fixture([("project.godot", mode, obj(
            j1.obj("blob", public_index["project.godot"][1]).replace(b"per_second=60", b"per_second=50")))])
        reject("different_tick_rate_with_coherent_new_receipt", "incompatible changed engine/player",
               receipt=draft(comm, t), commit_id=comm, tree_id=t)
        school_git = C["Git"](repo)
        git(repo, "replace", b, cp)
        ctl(school_git.commit(b)[0] == bt, "Git replacement source spoof was not ignored")
        positives["git_replace_ref_ignored"] = "READ_ORIGINAL_COMMIT_BYTES"

        # End-to-end CLI for the otherwise intentionally private receipt intake.
        rec_path = scratch/"receipt.json"
        rec_path.write_bytes(C["canonical"](baseline_receipt))
        cli_base = [*readback_path, "--j1-git-dir", repo, "--commit", b, "--tree", bt,
                    "--challenge", CHALLENGE, "--engine-file", synthetic_engine]
        drafted = cli(*cli_base, "draft-receipt")
        ctl(drafted.returncode == 0 and json.loads(drafted.stdout) ==
            {"state": "DRAFT_ONLY_NOT_EXTERNAL_APPROVAL", "unsigned_receipt_candidate": baseline_receipt},
            "CLI draft is exact and explicitly untrusted")
        actual = cli(*cli_base, "--receipt", rec_path, "--trusted-receipt-sha256",
                     C["sha"](rec_path.read_bytes()), "check")
        ctl(actual.returncode == 0 and json.loads(actual.stdout)["state"] == "EXACT_SOURCE_BOUND_NATIVE_HOLD",
            "CLI source binding")
        positives["cli_synthetic_draft_and_check_keep_native_hold"] = "DRAFT_AND_EXACT_SOURCE_BOUND_NATIVE_HOLD"
        bad = cli(*cli_base, "--receipt", rec_path, "--trusted-receipt-sha256", "ad"*32, "check")
        ctl(bad.returncode == 2 and not bad.stdout and b"external trusted pin" in bad.stderr,
            "CLI never emits partial success after invalid authorization pin")
        refusals["cli_bad_pin_no_success_output"] = "exit 2, empty stdout"
        ctl(json.loads(actual.stdout)["receipt_binding_method"] == "external_sha256_and_challenge_not_a_signature",
            "CLI must distinguish external pinning and a signature")
        sym_commit, sym_tree = fixture(ancestor_cases[0][2], name="exact CLI ancestor-link control")
        sym_receipt = mutated("candidate", {**baseline_receipt["candidate"], "commit": sym_commit, "tree": sym_tree})
        rec_path.write_bytes(C["canonical"](sym_receipt))
        wrong = cli(*readback_path, "--j1-git-dir", repo, "--commit", sym_commit, "--tree", sym_tree,
                    "--challenge", CHALLENGE, "--receipt", rec_path, "--engine-file", synthetic_engine,
                    "--trusted-receipt-sha256", C["sha"](rec_path.read_bytes()), "check")
        ctl(wrong.returncode == 2 and not wrong.stdout and b"candidate directory shadow" in wrong.stderr,
            "CLI must fail closed on a real tracked symlink ancestor")
        refusals["cli_tracked_symlink_ancestor_no_success_output"] = "exit 2, empty stdout"

    result = {
        "schema": "orom.j2.lr101.compatibility-control-replay/1",
        "actual_comparators": {"public_90_commit": C["PUBLIC"], "public_90_tree": C["PUBLIC_TREE"],
                               "tracked_paths": public["tracked_paths"], "actual_j2_published_files": real["package_files"],
                               "actor_configuration_and_model": public["motion"],
                               "public_historical_cli_sha256": C["sha"](historical_cli.stdout),
                               "missing_current_inventory_cli_sha256": C["sha"](inventory_cli.stdout),
                               "six_package_inventory_sha256": real["packages_inventory_sha256"]},
        "tests_are_synthetic_except_exact_public_source_readbacks": True,
        "fixture_engine_is_a_synthetic_nonexecuted_elf_header_not_godot": True,
        "synthetic_positives": positives, "negative_controls": refusals,
        "negative_controls_count": len(refusals), "synthetic_positives_count": len(positives),
        "current_j1_receipt_obtained": False, "historical_private_tree_read": False,
        "native_runtime_certified": False,
    }
    sys.stdout.buffer.write(C["canonical"](result))
    return 0


if __name__ == "__main__":
    sys.exit(main())
