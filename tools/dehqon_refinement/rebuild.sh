#!/usr/bin/env bash
# Offline CC0 OROM ordinary pickup art. Uses a known baseline for exact mechanical nodes.
set -euo pipefail
if [[ $# -ne 2 ]]; then
  printf 'Usage: %s exact-a73-dehqon.glb empty-output-folder\n' "$0" >&2
  exit 2
fi
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
original="${OROM_DEHQON_AUTHOR_SOURCE:-$here/..}"
blender="${BLENDER:-blender}"
source="$(realpath -- "$1")"
mkdir -p -- "$2"
out="$(cd -- "$2" && pwd)"
if [[ -n "$(find "$out" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  echo 'Refusing to use nonempty output' >&2; exit 2
fi
printf '22b1ca22498f8b70ef4d785b5a011b7399f3d28399d65165ecf4ed64988cb88f  %s\n' "$source" | sha256sum -c -
"$blender" --version | head -1 | grep -Fx 'Blender 4.3.2'
(cd -- "$original" && sha256sum -c "$here/source.sha256")
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/tools" "$scratch/assets/rural_vehicle"
for p in build_rural_pickup.py rural_meshlib.py; do cp "$original/$p" "$scratch/tools"; done
(cd -- "$scratch/tools" && patch --batch --fuzz=0 -p1 < "$here/source.patch")
cp "$here/dehqon_body.py" "$here/dehqon_trim.py" "$scratch/tools/"
"$blender" -b -t 3 -P "$scratch/tools/build_rural_pickup.py"
python3 "$here/merge_dehqon.py" "$source" "$scratch/assets/rural_vehicle/rural_pickup.glb"   "$out/rural_pickup.glb" "$out/dehqon-art-receipt.json"
