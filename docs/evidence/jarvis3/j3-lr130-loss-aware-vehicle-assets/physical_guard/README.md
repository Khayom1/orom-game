# LR-130 native physical invariance guard

The sanctioned eager GLB yard and the exact published glTF baseline matched on **all 50,320 physical leaf comparisons**. This includes 39,292 numeric values (every measured difference was zero, not merely within its declared tolerance) and 11,028 exact fields. Each edition passed 775 native checks on official Godot 4.6.3, live built-in Jolt at 60 Hz. The guard independently saw **all 40 exact GLBs** as attached visible resources across the 24 same-ID near/far pairs. It did not infer that from filenames on disk.

This is a **physical invariance result for the exact eager comparison**, not a progressive-loading, graphics-rendering, Android, FPS, stock, or real-driver-seat result. The read-only predecessor is published commit `b6a011458cda6d88faa7b4540b2dc9a8e040f846` / tree `6e980ce8ddffe1af5834007324ec9c9740115ccf`. Packed generated manifest SHA-256 `fd2d09f7f1987a096c462e0eb659f58ba43c62ac9d506652689417455cb51d20`; executed packed stage file-map SHA-256 `c53ada8b237f39278d9cd9a9fc2aebd104b46119ce43dc2975cc92d13a7d0cbe`. Actual native replay of any later loading/LOD change is a separate obligation.

## What was kept independent

- The stage SHA gate protects 14 exact files: registry, chassis pair, three control/seat/adapter scripts, four powertrain components/calibrations, and four condition components/profiles. Project physics settings and the configured scene entry stay exact. A changed disposable condition source was refused before native import.
- The configured main scene is actually mounted: all 24 original identities/trims and positions with four-wheel support, two native box hull shapes per vehicle, and one actual road body with unchanged shape and layer/mask. In the separate controlled course the same registry positions are reused. Passive near/far state changes cannot supply hit shapes, affect road versus roof rays, shift seat anchors, alter approach/corridor capsule tests, or modify signed wheel/body motion.
- The controlled native trace captures wheel normal contact loads, travel, traction forces, longitudinal slip, steering and angular speed; hull contact; forward motion; shaft output torque per wheel; condition factors and revision; fuel/odometer and drive authority; loaded engine RPM and audio control readbacks. The slip field name in the raw trace is not a tire pressure measurement. Controls are fixed and alternate damp versus dry lanes. Every real body drove into its own recognized static collision barrier, about 3.5–6.5 m/s peak approach in this fixture. No position or force is synthesized to manufacture a vehicle pass.
- The door gate authorizes only the app's **external detached virtual controls**, not stock actor/player entry or cabin headroom. A real collider on the door-corridor mask blocked the virtual entry and restored it after removal. Each of the 24 admitted and released independently in both loaded visual states.
- Native negative controls discriminate a physical body hidden below visual nodes, a wider hull of the same shape type (which still passed coarse native assertions), a shifted seat marker, loss of wheel ray support, and fake no-motion. All were in disposable copies, not the product. The independent comparator makes native live numeric and exact structural checks, not only protected-byte checks.

## Run

Supply locally hydrated, already authorized stage roots; the script never obtains them from elsewhere. The only outputs from replay go into ignored `.runs/`. Omit `--negative-controls` for just the clean two-edition comparison. Optional repeat under `python3 -OB` checks runner reproducibility without Python assertions.

```sh
python3 -B run_guard.py \
  --godot /path/Godot_v4.6.3-stable_linux.x86_64 \
  --baseline /path/authorized-glTF-yard \
  --packed /path/authorized-eager-GLB-yard \
  --packed-manifest-sha256 fd2d09f7f1987a096c462e0eb659f58ba43c62ac9d506652689417455cb51d20 \
  --negative-controls --out "$PWD/.runs/replay"
sha256sum -c SOURCE_SHA256SUMS
```

`summary.json` records exact custody and the numerical bins, and the canonical `.native.json.gz` receipts retain each native frame checkpoint and actual attached resource path. The staged file-map digest is the SHA-256 of compact, sorted JSON containing each copied relative path mapped to the SHA-256 of the exact bytes, plus final LF; it does not include generated native import caches or the test probe itself. The protected role excludes transport-only visual presentation files to permit the sanctioned packing, but active collider and loaded-resource tests still inspect the realized result.
