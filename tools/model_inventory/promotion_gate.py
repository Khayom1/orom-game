"""Verify a manually reviewed OROM candidate against the staged (not worktree) bytes.

This is a release fence, not a visual scoring algorithm or a phone benchmark.
A reviewer must still inspect the exact in-engine images and enter honest scores.
"""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess


class Hold(ValueError):
    """Candidate is not eligible for promotion."""


ASSETS = {
    "school": ("assets/school/orom_school_near.glb", "assets/school/orom_school_far.glb"),
    "hospital": ("assets/hospital/hospital_near.glb", "assets/hospital/hospital_far.glb"),
    "reception": ("assets/reception/reception_near.glb", "assets/reception/reception_far.glb"),
    "grocery": ("assets/storefronts/grocery_near.glb", "assets/storefronts/grocery_far.glb"),
    "pharmacy": ("assets/storefronts/pharmacy_near.glb", "assets/storefronts/pharmacy_far.glb"),
}
TOWN_RUNTIME = {
    "assets/town/chashmasor_canopy.png",
    "game/chashmasor_grove.gd",
    "game/chashmasor_streetscape.gd",
    "game/chashmasor_road_wear.gd",
    "game/chashmasor_town.gd",
    "game/chashmasor_tree_mesh.gd",
    "game/rural_world.gd",
    "shaders/chashmasor_paving.gdshader",
    "shaders/chashmasor_tree.gdshader",
}
CRITERIA = ("form", "materials", "detail", "identity", "workmanship")
HEX = re.compile(r"^[0-9a-f]{64}$")
OBJECT = re.compile(r"^[0-9a-f]{40}$")


def check(is_ok, reason):
    if not is_ok:
        raise Hold(reason)


def parse_path(s):
    check(isinstance(s, str) and s and "\\" not in s and ":" not in s, "Invalid manifest path")
    path = PurePosixPath(s)
    check(not path.is_absolute() and not any(p in (".", "..", ".git") for p in path.parts)
          and path.as_posix() == s and path.parts, "Nonportable manifest path " + s)
    return s


def strict_json(text):
    def obj(pairs):
        result = {}
        for key, value in pairs:
            check(key not in result, "Duplicate JSON key: " + key)
            result[key] = value
        return result
    return json.loads(text, object_pairs_hook=obj)


def git(root, *args):
    value = subprocess.run(["git", "-C", str(root), *args], capture_output=True, check=False)
    check(value.returncode == 0, "Git command failed: " + " ".join(args))
    return value.stdout


def inspect_proof(proof_root, row):
    name = parse_path(row["path"])
    size = row["bytes"]
    sha = row["sha256"]
    check(type(size) is int and size > 0 and isinstance(sha, str) and HEX.fullmatch(sha), "Invalid proof signature")
    path = (proof_root / name).resolve()
    check(path.is_relative_to(proof_root) and path.is_file(), "Proof missing or outside receipt root: " + name)
    payload = path.read_bytes()
    check(len(payload) == size and hashlib.sha256(payload).hexdigest() == sha, "Proof bytes mismatch: " + name)


def gate(repo, manifest, proofs):
    pinned = manifest["base"]
    check(isinstance(pinned, str) and OBJECT.fullmatch(pinned), "Invalid exact base SHA")
    check(git(repo, "rev-parse", "HEAD").decode().strip() == pinned, "Checkout differs from review base")
    changed = {p.decode() for p in git(repo, "diff", "--cached", "--name-only", "-z", "--no-renames").split(b"\0") if p}
    check(changed, "No staged changes")
    check(not any(x.startswith(("assets/bazaar/", "tools/chashmasor_bazaar/", ".github/"))
                  or x == "export_presets.cfg" for x in changed), "Protected bazaar/release inputs changed")
    accepted = {}
    covered = set()
    for a, row in manifest["assets"].items():
        check(a in ASSETS or a == "town", "Unknown asset group: " + a)
        scores = row["scores"]
        check(set(scores) == set(CRITERIA), a + ": rubric incomplete")
        check(all(type(n) is int and 14 <= n <= 20 for n in scores.values()), a + ": at least one dimension is below 14/20")
        total = sum(scores.values())
        check(total == row["score"] and total > 80 and str(row["reviewed_by"]).strip(), a + ": requires independent score strictly greater than 80")
        check(row["surface"] == "stock_game" and row["renderer"] == "godot_mobile", a + ": requires native game evidence")
        for kind in ("native_report", "screen_a", "screen_b"):
            inspect_proof(proofs, row[kind])
        check(len({row[k]["sha256"] for k in ("screen_a","screen_b")}) == 2, a + ": screenshots must show two unique stock-game views")
        packed = {parse_path(path): signature for path, signature in row["models"].items()}
        if a == "town":
            check(set(packed) <= TOWN_RUNTIME and {"game/rural_world.gd", "game/chashmasor_town.gd"} <= set(packed),
                  "town: procedural scene exceeds review scope or core files absent")
            check(set(packed) == changed.intersection(TOWN_RUNTIME),
                  "town: receipt must cover every staged streetscape runtime file")
            for path, sig in packed.items():
                payload = git(repo, "show", ":" + path)
                check(len(payload) == sig["bytes"] and hashlib.sha256(payload).hexdigest() == sig["sha256"],
                      "town: staged procedural input differs from reviewed bytes: " + path)
            if "viewport" in row:
                paired = row["viewport"]
                check(set(paired) == {"district", "quarter"}, "town: both matching aerial viewpoints are required")
                for label, counts in paired.items():
                    prior, newer = counts["before"], counts["after"]
                    check(type(prior) is int and type(newer) is int and 0 < newer < prior,
                          "town: visible triangle improvement missing in " + label)
                accepted[a] = {"score": total, "visible_triangles": paired}
            else:
                # A stable procedural component can be compared in isolation
                # where world streaming/lighting makes whole-viewport totals
                # incomparable. Never describe this as scene-wide savings.
                grove = row["controlled_grove"]
                prior, newer = grove["before"], grove["after"]
                check(grove["view"] == "town-district" and grove["tree_count"] == 45
                      and type(prior) is int and type(newer) is int and 0 < newer < prior,
                      "town: exact comparison of the same 45 trees is missing")
                accepted[a] = {"score": total, "grove_triangles": grove}
            continue
        old = set(ASSETS[a])
        expect_glb = old
        expect_scn = {p.removesuffix(".glb") + ".scn" for p in old}
        check(set(packed) == expect_glb or set(packed) == expect_scn,
              a + ": missing a complete near/far pair")
        check(not covered.intersection(packed), "One staged model cannot certify two assets")
        before = sum(len(git(repo, "show", pinned + ":" + p)) for p in old)
        after = 0
        for p, sig in packed.items():
            payload = git(repo, "show", ":" + p)
            check(len(payload) == sig["bytes"] and hashlib.sha256(payload).hexdigest() == sig["sha256"],
                  a + ": staged model differs from reviewed bytes: " + p)
            after += len(payload)
        check(after < before, a + ": the exact near/far pair did not get smaller")
        check((old | set(packed)).intersection(changed), a + ": no model files staged")
        if set(packed) == expect_scn:
            check(old <= changed, a + ": source GLBs were not both removed from runtime")
            for p in old:
                check(not git(repo, "ls-files", "--", p).strip(), a + ": duplicate author input still in runtime: " + p)
        covered.update(old | set(packed))
        accepted[a] = {"score": total, "model_bytes_before": before, "model_bytes_after": after}
    # Include all declared paths. Anything newly built outside these groups
    # (like terrain/character prototypes) needs a separate promotion policy.
    unexpected = {p for p in changed if p.lower().endswith((".glb", ".scn", ".blend", ".fbx")) and p not in covered}
    check(not unexpected, "Staged models lack an accepted receipt: " + ", ".join(sorted(unexpected)))
    check(accepted, "No independently accepted model is staged")
    return accepted


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo", type=Path, default=Path("."))
    p.add_argument("--receipt", type=Path, required=True)
    p.add_argument("--proof-root", type=Path, required=True)
    args = p.parse_args()
    try:
        approved = gate(args.repo.resolve(), strict_json(args.receipt.read_text()), args.proof_root.resolve())
    except (Hold, KeyError, AttributeError, OSError, TypeError, ValueError) as exc:
        p.exit(1, f"HOLD: {exc}\n")
    print(json.dumps(approved, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
