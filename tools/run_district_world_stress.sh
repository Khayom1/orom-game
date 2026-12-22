#!/usr/bin/env bash
# Use the Android preset's PCK and a stock matching desktop Godot build.
# Input pack must be outside the checkout or may be passed via an absolute path.
set -euo pipefail
if [[ $# != 2 ]]; then
  printf 'Usage: %s <godot-executable> <android-preset.pck>\n' "$0" >&2
  exit 2
fi
engine=$(realpath -- "$(command -v -- "$1")")
pack=$(realpath -- "$2")
script=$(realpath -- "$(dirname "$0")/../qa/yozgand_world_physics_stress.gd")
[[ -x "$engine" && -f "$pack" && -r "$pack" && -s "$pack" && -r "$script" ]]
case "$pack" in *.pck) ;; *) echo "Pass an exported .pck file." >&2; exit 2;; esac
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/empty" "$work/data" "$work/config" "$work/cache"
# Both cwd and --path must be clean; running from the checkout can silently
# let a loose shader or GDScript satisfy a dependency missing from the PCK.
cd "$work/empty"
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
"$engine" --headless --fixed-fps 60 --path "$work/empty" --main-pack "$pack" --script "$script" -- --android-safe-profile 2>&1 | tee "$work/log"
# Enforce the complete, single-valued machine protocol, not any green line.
python3 - "$work/log" <<'PY_LOG'
import json
import re
import sys
from pathlib import Path

text = Path(sys.argv[1]).read_text(encoding="utf-8", errors="replace")
lines = text.splitlines()
def fail(reason):
    raise SystemExit(f"World stress gate failed: {reason}")

# A desktop engine may read the Android data pack without its optional extension.
# Only this complete, exact warning block is excused, never other load failures.
lib = "res://addons/webrtc_native/webrtc_native.gdextension"
expected = [
    'ERROR: Condition "!FileAccess::exists(path)" is true. Returning: ERR_FILE_NOT_FOUND',
    'ERROR: Condition "!FileAccess::exists(path)" is true. Returning: ERR_FILE_NOT_FOUND',
    f"ERROR: GDExtension dynamic library not found: '{lib}'.",
    f"ERROR: Error loading extension: '{lib}'.",
]
errors = [line for line in lines if re.match(r"^\s*(?:SCRIPT ERROR|ERROR|Parse Error|Parser Error):", line, re.I)]
if errors and errors != expected:
    fail("runtime error: " + next((e for e in errors if e not in expected), errors[0]))
if any(line.startswith("FAIL ") for line in lines):
    fail("failed native check in log")
done = [line for line in lines if re.match(r"^\s*WORLD_STRESS(?:\s|$)", line)]
if len(done) != 1 or not re.fullmatch(r"WORLD_STRESS ([1-9][0-9]*)/\1", done[0]):
    fail("expected exactly one WORLD_STRESS n/n with n > 0")
reports = [line for line in lines if re.match(r"^\s*WORLD_STRESS_METRICS(?:\s|$)", line)]
if len(reports) != 1 or not reports[0].startswith("WORLD_STRESS_METRICS "):
    fail("expected exactly one WORLD_STRESS_METRICS report")
try:
    m = json.loads(reports[0].removeprefix("WORLD_STRESS_METRICS "))
    checks = (
        isinstance(m, dict)
        and all(type(m[k]) is int for k in (
            "physics_hz", "streamed_nodes_added_while_idle", "streamed_nodes_removed_while_idle",
            "native_sign_contacts", "native_sign_queries", "peak_timber_compounds",
            "peak_sign_compounds", "observed_ticks",
        ))
        and m["physics_hz"] == 60
        and m["streamed_nodes_added_while_idle"] == m["streamed_nodes_removed_while_idle"] == 0
        and 0 < m["native_sign_contacts"] == m["native_sign_queries"]
        and 0 < m["peak_timber_compounds"] <= 9
        and 0 < m["peak_sign_compounds"] <= 2
        and m["observed_ticks"] > 0
    )
except (ValueError, TypeError, KeyError):
    checks = False
if not checks:
    fail("native metrics invalid, incomplete, or over budget")
PY_LOG
