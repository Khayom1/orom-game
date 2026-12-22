#!/usr/bin/env bash
# Author exact pharmacy revisions without altering the accepted Grocery V10 recipe.
set -euo pipefail
if [[ $# -ne 1 ]]; then
  echo "Usage: GODOT=/path/to/godot-4.6.3 ${0} /fresh/output/folder" >&2
  exit 2
fi
here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
original="${OROM_GROCERY_V10_SOURCE:-$here/../chashmasor_storefronts}"
godot="${GODOT:-godot}"
export GODOT_SILENCE_ROOT_WARNING=1
mkdir -p -- "$1"
out="$(cd -- "$1" && pwd)"
if [[ -n "$(find "$out" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
  printf 'Refusing to use nonempty output directory: %s\n' "$out" >&2
  exit 2
fi
if [[ ! "$("$godot" --version)" == 4.6.3.* ]]; then
  echo 'Pharmacy V12 requires Godot 4.6.3.' >&2
  exit 2
fi
(cd -- "$original" && sha256sum -c "$here/v10-source.sha256")
scratch="$(mktemp -d)"
trap 'rm -rf -- "$scratch"' EXIT
mkdir -p "$scratch/source" "$scratch/editor"
for f in ao.cpp build.py curated.py finish.py pack.gd retail.py; do cp "$original/$f" "$scratch/source/"; done
(cd -- "$scratch/source" && patch --batch --fuzz=0 -p1 < "$here/v12-source.patch")
cp "$here/pharmacy.py" "$scratch/source/"
g++ -O3 -std=c++17 "$scratch/source/ao.cpp" -o "$scratch/ao"
cat > "$scratch/editor/project.godot" <<'ENGINE'
config_version=5

[application]
config/name="Chashmasor Pharmacy V12 author workspace"
config/features=PackedStringArray("4.6", "Mobile")

[rendering]
renderer/rendering_method="mobile"
renderer/rendering_method.mobile="mobile"
ENGINE
python3 "$scratch/source/build.py" --stage "$scratch/editor" --ao-exec "$scratch/ao" --kind pharmacy
cp "$scratch/source/pack.gd" "$scratch/editor/"
"$godot" --headless --path "$scratch/editor" --editor --import
"$godot" --headless --path "$scratch/editor" --script res://pack.gd -- lossy pharmacy
mkdir -p "$out/runtime" "$out/author-validation"
for lod in near far; do
  cp "$scratch/editor/optimized/lossy/pharmacy_$lod.scn" "$out/runtime/"
  cp "$scratch/editor/assets/storefronts/pharmacy_$lod.glb" "$out/author-validation/"
done
cp "$scratch/editor/evidence/assets.json" "$out/author-validation/"
(cd -- "$out" && sha256sum runtime/*.scn author-validation/*.glb)
