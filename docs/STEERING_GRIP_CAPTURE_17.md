# Additive steering grip observer — prepared source, not yet run

The observer preserves the published seven-view cabin sequence from
`ac2accb890054f917201826e835c9da22f3e8081`. Its exact source SHA-256 remains
`ab1e67e045a67a56545e0e97987d7d5a5092886255978fc386b1e49ad04393b4`.
It is included byte-for-byte as `qa/cabin_quality_pose_capture.gd` and extended
by `qa/steering_grip_quality_capture.gd`. The independent original six-view
Cabin23 observer is not edited or replaced.

The existing seven views retain actual context entry, seat animation,
production C/A/D/Space input, a stopped/range-validated door hold, real hinge
animation, ordinary third-person view, three doorway views and three
passenger views. No driver bone, seat, wheel transform, material, collision
or visibility is rewritten by the added observer.

Only after all seven views and their accumulated checks pass, and the actual
steering has returned to centre, does the observer append six disclosed close
cameras: door-side and passenger-side, each at neutral, left and right lock.
Those states use the same real key input and bounded steering-return methods.
The original entire-body/vehicle-visibility and braked-car checks still run
for every new screenshot. The added framing check uses every actual weighted
hand vertex, rather than only wrist centres.

## Surface evidence

`qa/steering_grip_surface_observer.gd` is a read-only `RefCounted` helper. Its
triangle-distance, three-ray membership and weighted-skin functions are copied
byte-for-byte from the separately executed 0eaa native oracle. A focused source
test verifies that exact block against the unchanged native test SHA-256
`78e92866ca0b6d687452074f46465f60417128ccecb9b8f186b97978fc94742e`.
It creates no SceneTree or replacement mesh and applies no pose.

After each actual screenshot, both hands are measured in the live scene
against the actual imported rim. The existing native thresholds remain:
three-ray agreement; no skin penetration beyond 2 mm; at least three supported
palmar samples within 6 mm and a minimum distance below 4 mm; opposed palm
normal above 0.5; all five digit surfaces within 8 mm; thumb/finger opposition
on opposite sides of the actual rim; and phalanx length error below 0.1 mm.
The full per-vertex distances, ray counts and skin/rim points are retained.
Actual mesh arrays are recorded once. This extends the observation to the
production driving pose; it does not turn a geometric pass into art approval.

## Reports and originals

- `build/cabin-quality-pose.json`: the inherited final report, now containing
  all actual samples/stills/checks, unchanged audio-retirement/source assertions,
  and the final inherited native exit result.
- `build/steering-grip-close-original-seven.json`: an immutable phase snapshot
  immediately before the additional views. It explicitly says teardown has
  not yet run and does not claim a final result.
- `build/steering-grip-close.json`: six new still records, all actual rim
  geometry and the accumulated pre-teardown checks. It also labels its phase
  and points to the inherited final report for overall completion.
- Seven original PNG labels remain unchanged under `build/cabin-quality-pose-`.
  Added labels are `close-door-{neutral,left,right}` and
  `close-passenger-{neutral,left,right}` under the same prefix.

The final marker is the inherited `OROM_CABIN_POSE_CAPTURE_OK`; the outer
controller must additionally require all thirteen images, both phase reports,
the unchanged inherited source, actual Mobile rendering, clean logs and full
source/asset/import/backend identity. A partial phase report cannot satisfy
overall acceptance. No fixed 219/222-frame assumption is carried forward.

The prior run's original 219 samples, seven images and 222-frame AVI remain
separate. Its rejected per-frame-delta receipt also remains false. The later
primary-source cadence audit used Godot 4.6.3's cumulative physics-jitter
bound, not an assumption that every process delta is exactly 0.05 seconds.
The new actual movie must be decoded and checked independently. Twenty FPS
is an encoding choice, not a device performance measurement.

## Proposed next launch sequence — requires a separate engine grant

The source parent for this observer is the separately published rim repair
`c7afca55f6b1a489fd0a6f0bc7bdbd29efa8d8e8`. Its raw SUV SHA-256 is
`f7d525306d492b1c8fb1d92a19ef58d99ef105fb51a5bc1930a5b7ffb6966773`;
the pickup is
`22b1ca22498f8b70ef4d785b5a011b7399f3d28399d65165ecf4ed64988cb88f`.
The earlier imported 0eaa results do not cover either new raw model.

1. Materialize a fresh ordinary Git checkout of the chosen published observer
   source in `/home/agent`. Keep real private raw files and private generated
   `.import` sidecars and cache. The two new GLBs must never be paired with old
   borrowed import links. Preserve source hashes before/after import and use
   the original configure/reimport policy and any required source-matched bake.
2. Run the unchanged actual skin/rim oracle under the original 120-second
   headless/Dummy/fixed60 bound. Keep its JSON/log separate from every earlier
   0eaa result. Run the unchanged original 90-check steering gate separately.
3. Run the unchanged six-view Cabin23 with its original 300-second outer and
   285-second owned-display bounds; no fixed FPS. Preserve all six original
   images and actual scene/source records.
4. Under another explicit slot, run this observer with actual Mobile/Vulkan,
   1280×720, Dummy audio and native MovieMaker at 20 FPS, retaining the original
   300/285-second bounds. Use a fresh output/userdata directory and original
   absolute movie path in the launch receipt. A timeout is a preserved failure,
   not permission to shorten a gate or remove a view.
5. Inspect all original full-body and close-up images plus the actual decoded
   sequence. Require exact source/asset/engine/backend inventories before and
   after, and actual native report/media hashes. No inferred natural-hand,
   physical-device, subjective audio or overall AAA-art acceptance is allowed.

### Private import and command contract

Use a fresh ordinary checkout such as
`/home/agent/orom-steering-rim-import`, detached at the published observer
commit. Its Git checkout supplies every tracked file, including both repaired
GLBs. Restore only missing, untracked raw assets from the frozen, verified
`/tmp/orom-integration17/assets` donor. Copy the actual file bytes into private
regular files; do not link or copy the donor's `.godot` directory, `.import`
sidecars, generated cache or baked settlements. Record each copied path,
size, source hash and destination hash. A tracked-file collision is refused;
the donor's different earlier vehicle models must never overwrite this
checkout. The donor's actual commit and existing input-provenance receipt
are recorded in the preparation proof, rather than described as the new
candidate's source.

Under a separate preparation grant, run the source's existing sequence:
headless editor import, `tools/configure_imports.py`,
`tools/cabin_quality_assets.py --configure-import`, headless editor reimport,
`tools/check_texture_cache.py`, and `tools/bake_settlements.gd` with the
`OROM_SETTLEMENT_BAKE_OK` marker. Both editor passes and baking use the pinned
official engine and explicit Dummy audio. Each preparation command has its
own bounded deadline and full log; all tracked blob bytes and file modes
must remain exact after every step. Validate generated texture headers and
record the new private imports and baked meshes before native acceptance.
The earlier read-only linked runtime view is not an editor destination.

The exact later engine argument arrays are:

```text
<engine> --headless --verbose --audio-driver Dummy --fixed-fps 60 --path <private-checkout> --script res://qa/steering_grip_quality_test.gd
<engine> --headless --verbose --audio-driver Dummy --fixed-fps 60 --path <private-checkout> --script res://qa/steering_quality_contacts.gd
<engine> --verbose --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan --resolution 1280x720 --path <private-checkout> --script res://qa/cabin_quality_capture.gd
<engine> --verbose --audio-driver Dummy --rendering-method mobile --rendering-driver vulkan --resolution 1280x720 --fixed-fps 20 --write-movie <fresh-absolute-evidence-path>/steering-grip-close.avi --path <private-checkout> --script res://qa/steering_grip_quality_capture.gd
```

Each native gate retains its independent 120-second limit. Each rendered
gate is a separate launch through the existing authenticated owned-display
wrapper with a 285-second child limit and a 300-second outer controller
limit, plus a separately scheduled cleanup allowance. No later gate starts
without its own engine allocation. Reports, output directories and userdata
must be fresh; the controller binds the complete actual argv, source, raw
assets, private imports, engine and Vulkan backend before and after.

The official executable SHA-256 remains
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
The native model oracle marker is `OROM_STEERING_GRIP_QUALITY_OK`;
its report is `build/steering-grip-quality.json`. The retained steering gate
and original Cabin23 keep their existing markers and reports. This new
observer inherits `OROM_CABIN_POSE_CAPTURE_OK` and additionally requires its
two phase reports, all thirteen original PNGs, final clean teardown and the
decoded actual movie. Actual commands and measured completion times will
be recorded only when those jobs execute.

Only the nine source-scope tests have been prepared and executed for this
observer. No Godot parse, import, native scene or rendered thirteen-view run
has occurred yet. Camera framing, integration and actual visual acceptance
remain pending; the old mechanical results are not substituted for them.
