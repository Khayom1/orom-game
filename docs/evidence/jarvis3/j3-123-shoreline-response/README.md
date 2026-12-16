# LR-123 B4 · Shoreline response

A **standalone Godot fixture**, not a patch to OROM's stock shoreline, vehicles, terrain, character controller, inventory or saves. The same deterministic scene is playable as a short exhibit and verifiable in headless Godot. Run it with **Space** to pause and **R** to replay, or add `-- --raised` to use the second water level.

![Calm shoreline contact map](cpu-calm.png)

The image above and [raised-water comparison](cpu-raised.png) are **CPU contact maps** made from the exact Godot observations. The maps use the pinned ripple/foam inputs and an independent top-view projection with labels and display colors. They are not a Godot framebuffer or a sign-off on renderer/device performance.

## Behavior and boundaries

- The toy patch spans 12 × 12 m and has a native GodotPhysics3D trimesh. A scheduled synthetic footfall casts down to that mesh and uses measured hit point and normal to place a shaped footprint. Relative to still water, high dry bank is above +0.245 m; the wet band spans +0.065–0.245 m. The guarded band between −0.065 and +0.065 m has no cue. A step under −0.065 m gets ripple/splash only. Duplicate foot contacts, unsupported surfaces, out-of-bounds and non-finite inputs are refused. These are local fixture decisions, not a new world surface classifier.
- A point stone at 60 Hz tests swept bank segments and estimates its crossing of a horizontal water plane by interpolating the enclosing segment. It compares measured seabed depth and estimated downward speed to horizontal speed. Shallow glancing contact can skip **at most twice**; speed and vertical restitution decay between skips. A steeper strike, exhausted skip budget, low speed or insufficient skip depth sinks if it contacts supported water. Bank and uncertain crossings emit no water response. This is not rigid-body, fluid, projectile or splash-force simulation.
- Still-water depth is authoritative here; the substrate is static and there are no rain inputs or dynamic waves. An exact detached shader include supplies the shore/fringe equation and a visual swash perturbation in foam, not a change to the contact plane. Event rings and droplets use pre-allocated instanced meshes; trailing edges are clipped against the analytic bed at an 18 mm water-side margin.
- J3-004's original material at `486bb208b3a8e2cb48b2c130e698656b8b3276f4` supplies the two 128 × 128 normal/foam textures. J3-012's exact dry/wet swatches at `c75188a971775f26e1c1d75095967139e6908f8d` supply land material colors. The only stock blob used is the read-only `shaders/shore.gdshaderinc` at `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`. All seven input blobs are hash-checked and copied into a **disposable** project, never committed as duplicate producer data. No external dependencies on stock runtime, world saves or HTTP services.

## Verified measurements

| Profile | Dry prints | Wet prints | Guarded | Wading | Stone response | Active peak (trail/ring/splash) |
|---|---:|---:|---:|---:|---|---|
| Calm +0.00 m | 4 | 3 | 2 | 3 | 2 skips → sink; steep → sink | 7 / 7 / 4 |
| Raised +0.12 m | 1 | 4 | 2 | 5 | 2 skips → sink; steep → sink | 5 / 9 / 4 |

Both profiles had measured stone events at ticks **107, 118, 123, 157**. In the calm case the first two skips fell at 0.311 m and 0.275 m depth. The greatest foot-ray difference from the continuous analytic bank was 0.373 mm. An independent triangle-interpolation oracle used a 50 μm tolerance for recorded foot rays and 30 μm for stone bed depths. This is a toy contact measurement, not an estimate of lake depth or real water motion.

- Pool caps **20 trail / 10 ring / 8 splash**, lifetimes **210 / 94 / 26 ticks**. Overfill retained cap, dropped 153 new requests in each independent lane, retired every slot, and recycled without allocation of additional render nodes. Peak three occupied cue batches plus two base meshes and one moving stone mesh; **4,608 static terrain triangles**, **1,408 maximum cue triangles** excluding the water plane, stone, HUD. These are topology and authored capacity counts, not tracked GPU draw calls, frame time, FPS or memory.
- The scripted runs issued 56 native geometry queries per profile, never more than two in any measured tick. Counts do not describe unconstrained callers. Both natural scenarios finished with zero occupied slots and drops.
- Godot **4.6.3.stable.official.7d41c59c4**: two fresh headless process replays matched every trace byte. Each ran 3,191 native checks, including repeated invariants, renderer-node visibility counts, texture resolution, real rays, contact modes, input refusals, overload/recycle and exhibit initialization. They use the headless dummy video adapter, so shader appearance, actual graphics backend, game integration and phone performance **remain unverified**.
- Six independent Python tests reconstruct exact triangle heights and cue lifetimes, compare both profiles, and inject seven faults. They pass normally and under optimized Python. The independent CPU map control found 2,404 calm and 3,050 raised pixels altered by cues before annotation; an empty cue set produces no changed pixels. PNGs are 760 × 584 each.

## Reproduce offline

Use local Git objects for the three immutable source commits, Python 3.11+, and the exact Linux x86-64 Godot binary above. No data fetch or install is performed. From the package layout root:

```sh
P=prototypes/jarvis3/j3-123-shoreline-response
T=tests/jarvis3/j3-123-shoreline-response
G=/path/to/repository/.git
GODOT=/path/to/Godot_v4.6.3-stable_linux.x86_64

python3 -B "$T/run.py" --git-dir "$G" --godot "$GODOT"
python3 -BO "$T/test_evidence.py"
python3 -B "$T/preview.py" --git-dir "$G"  # Optional: Pillow 13.0 + NumPy 2.3.5
python3 -B "$P/prepare.py" --git-dir "$G" --godot "$GODOT" --destination /tmp/orom-shoreline
"$GODOT" --path /tmp/orom-shoreline       # Desktop graphics needed for the interactive scene
```

Omit `--godot` on `run.py` for local receipt/provenance verification without a native rerun. Evidence intentionally separates live native checks, CPU projections and what still has not been measured. No stock integration, SDK/APK run, CI, PR or remote developer work is required.
