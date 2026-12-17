#!/bin/sh
# Rebuilds numeric proxy data and all fixture outputs in isolated scratch.
set -eu
base=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
[ "$#" = 1 ] || { echo "Usage: sh replay.sh /absolute/path/to/Godot_v4.6.3-stable_linux.x86_64" >&2; exit 2; }
engine=$(realpath "$1")
tmp=$(mktemp -d "${TMPDIR:-/tmp}/orom-age-proxy.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT HUP INT TERM
sha=$(sha256sum "$engine" | awk '{print $1}')
[ "$sha" = f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3 ]
[ "$("$engine" --version)" = 4.6.3.stable.official.7d41c59c4 ]
for track in positive repeat bad-support fake-motion invalid-profile; do
  d="$tmp/$track"
  mkdir -p "$d/config" "$d/data" "$d/cache" "$d/fixture"
  cp "$base/bench.gd" "$base/project.godot" "$base/profiles.json" "$d/fixture/"
  python3 - "$d/fixture" <<'PY'
import hashlib,json,pathlib,struct,sys
p=pathlib.Path(sys.argv[1])
j=json.loads((p/'profiles.json').read_text())['ages']
data=b'ORE1'+bytes([3])
for age in ('child','adolescent','elder'):
 a=j[age]
 fields=[a["height_m"],a["capsule_radius_m"],a["capsule_center_z_m"],*a["crown_sample_midpoint_m"]]
 for side in ('L','R'):
  r=a["sides"][side]
  fields.extend(r["sole"]["anchor_m"])
  fields.extend(r["hand"]["outer_contour_m"])
  for k in ('shoulder','hip','knee'): fields.extend(r['landmarks'][k]['center_m'])
 q=[round(x*10000) for x in fields]
 if len(q)!=36 or not all(-32768<=v<=32767 for v in q) or max(abs(x-y/10000) for x,y in zip(fields,q))>0.0000501:
  raise ValueError('profile encoding out of range')
 data+=struct.pack('<36h',*q)
if hashlib.sha256(data).hexdigest()!='715d37cd7ae9ff7c252c4ab799c25703f41fd28668db0e7b65a52a6718f3c607':
 raise ValueError('numeric anchor preimage mismatch')
(p/'age-anchors.bin').write_bytes(data)
PY
  rc=0; want=0; flag=''
  case "$track" in
    bad-support|fake-motion) want=3;flag="$track";;
    invalid-profile) want=2; printf BAD1 | dd of="$d/fixture/age-anchors.bin" bs=1 count=4 conv=notrunc status=none;;
  esac
  XDG_CONFIG_HOME="$d/config" XDG_DATA_HOME="$d/data" XDG_CACHE_HOME="$d/cache" GODOT_SILENCE_ROOT_WARNING=1 \
    timeout 30s "$engine" --headless --audio-driver Dummy --path "$d/fixture" --fixed-fps 60 --script res://bench.gd -- "$d" $flag >"$d/native.log" 2>&1 || rc=$?
  if [ "$rc" -ne "$want" ] || grep -qE 'SCRIPT ERROR|^ERROR:' "$d/native.log"; then
    cat "$d/native.log" >&2; exit 1
  fi
done
python3 - "$base/verified-aggregate.json" "$tmp" <<'PY'
import hashlib,json,pathlib,sys
a=json.load(open(sys.argv[1])); p=pathlib.Path(sys.argv[2])
def get(track, name): return (p/track/name).read_bytes()
def need(ok,msg):
 if not ok: raise ValueError(msg)
r=get('positive','physics-receipt.json')
need(r==get('repeat','physics-receipt.json'),'nonrepeatable positive receipt')
need(hashlib.sha256(r).hexdigest()==a['exact_run']['positive_receipt_sha256'],'native receipt changed')
clip=get('positive','shared-motion.res')
need(clip==get('repeat','shared-motion.res'),'native animation is not repeatable')
need(hashlib.sha256(clip).hexdigest()==a['retained_compact_subset']['shared_native_clip_sha256'],'native clip changed')
need(all(clip==get('positive',f'duplicate{i}.res') for i in range(3)),'COPIES not byte equal')
need(len(json.loads(get('bad-support','physics-receipt.json'))['failed'])==678,'support fault not detected')
need(len(json.loads(get('fake-motion','physics-receipt.json'))['failed'])==6,'no-motion fault not detected')
need(b'bad compact descriptor size, magic or count' in get('invalid-profile','native.log'),'bad profile not rejected')
print(f"PASS: {json.loads(r)['assertions']} assertions; exact repeated physics and clip; three deliberate negative modes.")
PY
