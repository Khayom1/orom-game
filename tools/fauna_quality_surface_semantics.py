#!/usr/bin/env python3
"""Candidate-only FAUNA-03 material semantics; pure GLB reads, no engine.

This is an external draft, separate from the original asset gates and the
immutable geometry contract. The pinned legacy asset is reported for comparison,
not required to possess tags that were introduced only in FAUNA-03.
"""

import argparse
from collections import Counter
from datetime import datetime, timezone
import hashlib
import importlib.util
import json
from pathlib import Path
import sys


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def inspect(contract, raw, manifest):
    glb = contract.Glb(raw)
    doc = glb.doc
    joint_names = [doc["nodes"][i]["name"] for i in doc["skins"][0]["joints"]]
    checks = []
    surfaces = []

    def check(name, passed, actual):
        checks.append({"name": name, "passed": bool(passed), "actual": actual})

    check("manifest binds actual exported bytes", manifest.get("sha256") == sha(raw)
          and manifest.get("bytes") == len(raw), {"sha256": sha(raw), "bytes": len(raw)})
    for primitive in doc["meshes"][0]["primitives"]:
        material = doc["materials"][primitive["material"]]
        name = material["name"]
        coat = "coat" in name
        attributes = primitive["attributes"]
        color = glb.accessor(attributes["COLOR_0"], "COLOR_0")
        # The installed exporter writes RGBA as normalized UNSIGNED_SHORT.
        # Half one quantization step (plus float rounding) is representation
        # error, not a relaxation of the shader's authored region contract.
        tag_tolerance = .5 / {5121: 255.0, 5123: 65535.0}[color.component_type] + 1e-7 if color.normalized else 1e-7
        positions = glb.accessor(attributes["POSITION"], "POSITION").values
        joints = glb.accessor(attributes["JOINTS_0"], "JOINTS_0").values
        weights = glb.accessor(attributes["WEIGHTS_0"], "WEIGHTS_0").values
        indices = sorted({row[0] for row in glb.accessor(primitive["indices"], "indices").values})
        rgba = {i: tuple(color.values[i]) if color.kind == "VEC4" else (*color.values[i], 1.0) for i in indices}
        out_of_range = [(i, component, value) for i, row in rgba.items()
                        for component, value in enumerate(row) if not 0.0 <= value <= 1.0]
        alpha_counts = Counter(round(row[3], 7) for row in rgba.values())
        diagnostic = {"name": name, "route": "coat" if coat else "details", "color_type": color.kind,
                      "indexed_vertices": len(indices), "alpha_mode": material.get("alphaMode", "OPAQUE"),
                      "component_type": color.component_type, "normalized": color.normalized,
                      "tag_quantization_tolerance": tag_tolerance,
                      "rgba_min": [min(row[k] for row in rgba.values()) for k in range(4)],
                      "rgba_max": [max(row[k] for row in rgba.values()) for k in range(4)],
                      "scalar_components_outside_0_1": len(out_of_range),
                      "outside_examples": out_of_range[:16],
                      "alpha_counts": dict(sorted(alpha_counts.items()))}
        check(name + ": author data includes exported RGBA", color.kind == "VEC4", color.kind)
        check(name + ": finite normalized RGBA scalar bounds", not out_of_range,
              {"count": len(out_of_range), "examples": out_of_range[:16]})
        check(name + ": material remains OPAQUE", material.get("alphaMode", "OPAQUE") == "OPAQUE",
              material.get("alphaMode", "OPAQUE"))

        def active(vertex):
            return [(joint_names[joint], weight) for joint, weight in zip(joints[vertex], weights[vertex]) if weight != 0]

        if coat:
            ears = {side: {"vertices": 0, "outer_alpha_1": 0, "lining_alpha_0": 0,
                           "transition_0_to_1": 0} for side in ("L", "R")}
            mistagged = []
            for vertex, row in rgba.items():
                influence = active(vertex)
                ear = next((side for side in ears if influence == [("ear_" + side, 1.0)]), None)
                if ear is not None:
                    counts = ears[ear]
                    counts["vertices"] += 1
                    counts["outer_alpha_1"] += row[3] == 1.0
                    counts["lining_alpha_0"] += row[3] == 0.0
                    counts["transition_0_to_1"] += 0.0 < row[3] < 1.0
                elif row[3] != 1.0:
                    mistagged.append(vertex)
            diagnostic["ears"] = ears
            diagnostic["non_ear_alpha_tags"] = mistagged[:16]
            for side, counts in ears.items():
                check("ear_" + side + ": outer/core/gradient masks exported",
                      all(counts[key] > 0 for key in ("outer_alpha_1", "lining_alpha_0", "transition_0_to_1")), counts)
            check("coat alpha tags remain on rigid ear bones only", not mistagged,
                  {"count": len(mistagged), "vertices": mistagged[:16]})
        else:
            # These two RGB values and alpha .5 are literal FAUNA-03 author
            # tags. The accessor's actual quantization defines the tolerance.
            palettes = {"iris": (.36, .255, .10), "pupil": (.018, .013, .009)}
            eyes = {side: {"iris": 0, "pupil": 0} for side in ("L", "R")}
            invalid = []
            for vertex, row in rgba.items():
                if row[3] == 1.0:
                    continue
                category = next((kind for kind, rgb in palettes.items()
                                 if max(abs(a-b) for a, b in zip(row[:3], rgb)) <= tag_tolerance), None)
                side = "L" if positions[vertex][0] < 0 else "R" if positions[vertex][0] > 0 else None
                if abs(row[3] - .5) <= tag_tolerance and active(vertex) == [("head", 1.0)] and category and side:
                    eyes[side][category] += 1
                else:
                    invalid.append(vertex)
            diagnostic["eye_alpha_0_5_counts"] = eyes
            diagnostic["invalid_detail_alpha_tags"] = invalid[:16]
            for side, counts in eyes.items():
                check("eye_" + side + ": iris and pupil alpha .5 exported", all(counts.values()), counts)
            check("detail tags are rigid-head iris/pupil .5; other details remain 1", not invalid,
                  {"count": len(invalid), "vertices": invalid[:16]})
        surfaces.append(diagnostic)
    check("one coat and one details surface", sorted(row["route"] for row in surfaces) == ["coat", "details"],
          [row["route"] for row in surfaces])
    return {"passed": all(row["passed"] for row in checks), "checks": checks, "surfaces": surfaces}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--candidate", required=True, type=Path)
    parser.add_argument("--manifest", required=True, type=Path)
    parser.add_argument("--receipt", type=Path)
    args = parser.parse_args()
    contract_path = args.repo / "tools/fauna_quality_mesh_contract.py"
    spec = importlib.util.spec_from_file_location("fauna_quality_mesh_contract", contract_path)
    contract = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = contract
    spec.loader.exec_module(contract)
    raw = args.candidate.read_bytes()
    manifest_raw = args.manifest.read_bytes()
    report = {"schema": "fauna03.material-semantic-draft.v1", "created_utc": datetime.now(timezone.utc).isoformat(),
              "candidate": {"path": str(args.candidate.resolve()), "bytes": len(raw), "sha256": sha(raw),
                            "manifest_path": str(args.manifest.resolve()), "manifest_sha256": sha(manifest_raw)},
              "sources": {str(Path(__file__).resolve()): sha(Path(__file__).read_bytes()),
                          str(contract_path.resolve()): sha(contract_path.read_bytes())},
              "scope": "Candidate-only authored material tags; geometry/runtime acceptance remains separate.",
              "argv": sys.argv, "engine_launched": False, "tests_run": False}
    report["candidate_semantics"] = inspect(contract, raw, contract.strict_json(manifest_raw, "candidate manifest"))
    reference, manifest = contract.load_reference(args.repo)
    reference_result = inspect(contract, reference, contract.strict_json(manifest, "reference manifest"))
    report["legacy_reference_comparison"] = {"sha256": sha(reference), "new_tags_required": False,
                                             "surfaces": reference_result["surfaces"]}
    report["passed"] = report["candidate_semantics"]["passed"]
    if args.receipt:
        contract.write_receipt(args.receipt, report)
    failed = [row["name"] for row in report["candidate_semantics"]["checks"] if not row["passed"]]
    print(json.dumps({"passed": report["passed"], "candidate_sha256": sha(raw), "failed_checks": failed}, indent=2))
    return 0 if report["passed"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
