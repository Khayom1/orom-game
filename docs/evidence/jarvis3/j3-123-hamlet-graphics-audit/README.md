# LR-123 A2 · Peer-render budget gate for the native A1 hamlet

This is an independent **read-only** scanner of the actual A1
`Навдараи озмоишӣ` scene, not the earlier A2 village surrogate and not
a second renderer. The exact [A1 packet](https://github.com/Khayom1/orom-game/commit/ae988f027550d9d5ee58e3073a5fd16f94f66e69)
is `ae988f027550d9d5ee58e3073a5fd16f94f66e69` / tree
`d2e68e9c5b806d90fef779c2c46ccc3dac203513`, direct #90 parent
`b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`. A1 and its exact house,
farm and rock inputs remain byte-for-byte unchanged. The peer hydrator
checks immutable Git objects, file modes, path bindings, SHA-256 and
length, original-work evidence, upstream manifest and A1 receipt.
It rejects ambient payloads, symlinks, external glTF and missing
hidden LOD assets before writing a new disposable fixture. Nothing
is installed into the stock game.

## Observed on exact Godot 4.6.3, native headless only

| Independent operation/layout budget | Result |
|---|---:|
| Staged A1 source files / exact borrowed glTF payloads | 4 / 12 (209,169 source bytes) |
| Meshes/surfaces present in scene tree [visible / resident] | 23 / 32 |
| Unique Mesh / Material resources resident | 14 / 13 |
| Surface triangles [initially visible / resident] | 14,742 / 15,366 |
| Terrain triangles / initial visible terrain fraction | 12,432 / 84.3% |
| Visible triangles [all-far / observed route maximum] | 14,556 / 14,866 |
| Analytic all-near workload ceiling, not declared reachable | 15,114 triangles |
| Preview-camera AABB candidates at default / tested peak | 23 / 23 |
| Texture-bearing material properties / unique Texture resources | 0 / 0 |
| Directional preview lights / shadow passes configured | 1 / 1 orthogonal |
| Configured directional edge / eligible house casters | 1024 px / 2 meshes, 744 triangles |
| Shadow-off profile | 1 light; 0 caster triangles, no shadow light |
| Preview camera/light/shadows all off | 0 each; collision and visible geometry policy independent |

Every required mesh, terrain tile and reachable near/far pair is
checked from Godot node and surface arrays, not just from A1's
authored counts. `visible` means **scene-tree visibility**. The camera
metric is only a conservative six-plane bounding-box candidate
count, not actual occlusion, bounds streaming or a GPU draw count.
The light profile specifies a budget, not the allocated atlas texture
or shader/framebuffer timing. No actual GPU storage, shadow work,
device performance or FPS is measured.

A separate deterministic route sent **298 valid** public observer
calls from alternating scanlines and individual anchor/hysteresis
crossings. It observed **31 distinct LOD masks**, **105 pair
switches**, and a 0–5 near-pair envelope. At every sampled call, an
independent 25/31 m distance oracle matched actual near/far mesh
nodes and preserved one visible slot per anchor; all four opted-in
proxy IDs survived unchanged. Three nonfinite/out-of-bounds observers
were refused without visibility mutation. The analytic ceiling
assumes all nine near slots for budgeting only; A1 did not exhibit
that state on this route. No actual driving geometry or physics
authority is inferred.

The native suite runs **1,228** predicates, including **19** injected
corrections refused: overly strict and loosened/malformed caps, both
LOD slots visible or hidden, missing hidden branch, hidden required
prop, texture/transparency/overlay/secondary material passes, unknown
visual instance, extra light/shadow cascades/map, sky and glow.
A separate fresh unimported negative fixture removes the exact
`ridgeline_far.gltf` before Godot imports; the A1 object stays unready
and its public LOD update refuses. The peer gate also refuses that
incomplete mount, independent of A1's flag. **13** portable pin/input
tests pass per normal and optimized Python mode. Replays are separate
environments; compare their canonical JSON to the frozen receipt.

## Reproduce

Use Python 3.10+, Git and the official Linux desktop Godot 4.6.3 binary;
all scene execution is headless in a disposable profile. Start in the
package checkout, and use a new outside-worktree bare Git directory:

```sh
git init -q --bare /tmp/hamlet-a1-producers.git
git --git-dir=/tmp/hamlet-a1-producers.git fetch --no-tags --depth=1 \
  https://github.com/Khayom1/orom-game.git \
  ae988f027550d9d5ee58e3073a5fd16f94f66e69:refs/heads/a1 \
  96363f5bb3a42b1a391ff7ba8963b80f9cf0a1c9:refs/heads/house \
  49467c88521b615ac4962aab99617cf44980a193:refs/heads/farm \
  d1853e2b58ac9f336a852b2a7d45ee6627e4f6d6:refs/heads/rocks

d=docs/evidence/jarvis3/j3-123-hamlet-graphics-audit
t=tests/jarvis3/j3-123-hamlet-graphics-audit
sha256sum -c "$d/SOURCE_SHA256SUMS"
python3 -B "$t/run_peer.py" --git-dir /tmp/hamlet-a1-producers.git \
  --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 | cmp - "$d/receipt.json"
python3 -OB "$t/run_peer.py" --git-dir /tmp/hamlet-a1-producers.git \
  --godot /path/to/Godot_v4.6.3-stable_linux.x86_64 | cmp - "$d/receipt.json"
```

The optional reusable controller entry point is
`budget_scan.gd::measure(scene_root, caps, preview_lighting,
preview_shadows, preview_camera)`. It scans loaded arrays, so use
it at load/validation or in a developer audit, not at frame cadence.
Explicit caps may tighten but cannot loosen or delete a policy key.
The exact typed defaults apply only to this A1 contract; a future
expanded candidate needs independent preimages and owner scope.
Native renderer draw/cull instrumentation and an authorized physical
A35 profile remain separate. No shared stock, PR, CI, APK, protected
merge, release, paid resources or other additions.
