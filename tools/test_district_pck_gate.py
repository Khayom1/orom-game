#!/usr/bin/env python3
"""Exercise the verifier with a known-good V2+ Android PCK and negative inputs."""

from __future__ import annotations

import argparse
import hashlib
from pathlib import Path
import subprocess
import tempfile


VERIFY = Path(__file__).resolve().with_name("verify_district_pck.sh")


def sha256(path: Path) -> str:
    with path.open("rb") as file:
        return hashlib.file_digest(file, "sha256").hexdigest()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("godot")
    parser.add_argument("pack", type=Path)
    parser.add_argument("expected_sha256")
    parser.add_argument("--missing-dependency-pack", type=Path,
                        help="Optional pre-V2 Android PCK: two real hard preloads were omitted")
    args = parser.parse_args()

    def require(pack: Path, digest: str, success: bool, *messages: str) -> None:
        result = subprocess.run(
            ["bash", str(VERIFY), args.godot, str(pack.resolve()), digest],
            capture_output=True, text=True, timeout=370, check=False,
        )
        output = result.stdout + result.stderr
        if (result.returncode == 0) != success or any(mark not in output for mark in messages):
            raise SystemExit(f"FAIL {pack.name}: exit={result.returncode}\n{output}")
        label = messages[-1] if not success else "complete clean-room district boot and native stress"
        print(f"PASS {label}")

    wrong = ("1" if args.expected_sha256.startswith("0") else "0") + args.expected_sha256[1:]
    require(args.pack, wrong, False, "PCK_VERIFY_FAIL SHA-256 mismatch")
    with tempfile.TemporaryDirectory() as tmp:
        empty = Path(tmp) / "empty fixture.pck"
        empty.touch()
        require(empty, sha256(empty), False, "readable nonempty .pck")
    if args.missing_dependency_pack is not None:
        older = args.missing_dependency_pack
        require(older, sha256(older), False,
                "PCK_DEP_FAIL missing res://game/yozgand/panj_school_pavers.gdshader",
                "PCK_DEP_FAIL missing res://assets/yozgand_real/wall_root_ecology.gd")
    require(args.pack, args.expected_sha256, True, "PCK_DEPENDENCIES ", "WORLD_STRESS ",
            f"PCK_VERIFIED_SHA256 {args.expected_sha256.lower()}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
