# LR-093 · Optional LR-087 housing threshold kit

An opt-in, source-only variant of the fictional compounds at
[ec2a1e2](https://github.com/Khayom1/orom-game/commit/ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3).
The original three compounds, five room entrances, courtyard gates, stock
far scenes, whole lots, walking paths, props, existing fixed colliders and
door/leaf transforms are retained. This variant neither adds households nor
changes a map or gameplay. It must be selected as a matching kit.

## Why this uses a corrected near variant

In the pinned near scenes, 160 mm-tall decorative plinth cuboids projected
7–44 mm outside the wall and into the original centered body envelopes
at all five door apertures. The far scenes did not contain those
protrusions. Adding a ramp to the untouched near scene would not make
the same approach physically clean in both render tiers.

Only **15** exact validated decorative cuboids that intersect the original
1.04 m-wide aperture ranges are cropped. Cuboid portions outside each
opening retain original coordinates, colors and normals; cut planes are
closed. Cuboids fully inside an aperture are omitted only from the opt-in
near file. No other source geometry or named leaf/gate vertex attributes
change. The original near scene remains available separately, and no
original file is overwritten. The corresponding pinned stock far scene
is unchanged. The exact cropping intervals and source triangle IDs are
in [threshold-evidence.json](threshold-evidence.json).

## Install one matched kit per chosen compound

1. Use this kit's [corrected near files](near/) with the exact
   **original stock far** from [the pinned source](../houses), one tier
   active at a time. Check hashes in [threshold-contract.json](threshold-contract.json).
   A lossless indexed original near scene is not this corrected near.
   Any future indexed reproduction must use these exact corrected sources
   and receive its own readback before substituting it.
2. Instantiate the matching [ramp mesh](ramps/) **once**, independent of
   the shell LOD. For each entry in the contract, use its exact ten
   compound-local points to create one static convex hull. Each visual
   ramp is made from the same vertices and is watertight. Apply the
   same rigid world transform as the shell; do not align the pieces
   by eye or mount duplicate mesh/shape copies to the two LODs.
3. Preserve flat stock yard and upper support. The ramp rises **70 mm**
   over **840 mm**, with an 840 mm centered crest and true sloping side
   flares. The flared maximum width is **2.52 m**; it remains inside
   its own lot. The lower part embeds **26 mm** into the existing
   yard support, and the raised edge meets the upper stock surface
   flush. A narrow unflared wheel strip would leave a new side lip
   on four existing approaches and must not be substituted.
4. The detached Ду ҳуҷра room faces exterior +X. Its inward direction
   is **−X**, as already drawn by its unchanged open leaf; the old
   metadata recorded +X. Use the explicit opt-in direction overlay in
   the JSON. The other four inward directions remain −Z. This does
   not implement door motion, change its pivot or replace the static leaf.
5. If rollback is needed, defer this site or entrance, remove its optional
   ramp and direction overlay and restore only the last separately approved
   world baseline. Do not re-enable the obstructing original near shell
   at an active entrance. Preserve the stock binaries as offline evidence
   unless separately accepted. J1 must confirm native seams, sweeps,
   walking/turning, off-center joins outside the 0.84 m crest, actual
   doors/NPC/camera, terrain support and LOD switching. No native game or APK ran.

## Evidence

| Compound | Near shell stock → corrected | Unchanged far | Shared ramp |
| --- | ---: | ---: | ---: |
| Ҳавлии сафед | 1,010 → 986 | 366 | 16 triangles / one primitive |
| Ҳавлии боғ | 2,050 → 2,014 | 594 | 32 triangles / one primitive |
| Ду ҳуҷра | 2,076 → 2,040 | 672 | 32 triangles / one primitive |

The audit checks exact Git blobs, doorway prism intersections in both
LOD sources (all **five** original near apertures refuse, all corrected
near and unchanged far pass that prism), unchanged rendered open
leaves and gates, fixed proxy and mesh separation, binary support
levels at left/center/right toe points, and continuous grades on the
unchanged centered route. The test uses a 0.64 m-wide, 1.90 m-high
source-space aperture witness, not civil accessibility certification.
The entire proposed inward leaf envelope stays at least **130 mm**
away from the nearest ramp; no claim is made about a native animation
or interaction. Numeric evidence and fail-closed controls are included.
No change to production, workflow, signing, cost, CI, or APK.

From this folder:

```sh
python3 -I -B build_threshold.py --stock /path/to/pinned/houses
# Optional: reproduce generated assets into a new empty directory:
python3 -I -B build_threshold.py --stock /path/to/pinned/houses --output /tmp/threshold-replay
```

Run with Python 3.10+ and standard library. The stock input is never
written to. See [LICENSE.txt](LICENSE.txt) for original LR-087 art
and this threshold derivative.
