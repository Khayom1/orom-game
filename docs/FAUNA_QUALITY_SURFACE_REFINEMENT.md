# FAUNA-03 — bounded ear, horn and hoof successor

## State and preserved baseline

**SOURCE PROPOSAL / UNBUILT / NO NEW NATIVE OR ART ACCEPTANCE.**
This work responds to LEAD-FAUNA-025 after the narrow bird-perception correction
was published at586871d3. The separate source view starts from frozen goat
source1ad8cc555cf1c7b226aa51678bb8af42cd612149. It contains no copied raw model or
import cache. That original checkout, actual mesh02d076d4f2, cache and evidence
remain untouched for their remaining original gates.

The original source has actual import acceptance,98 original posed assertions
with20pairs/40PNGs, and the original fauna18/18. Those results do not validate
this unbuilt successor. All40 originals were inspected across the existing
Fauna team. The narrower muzzle is visible, while ribbon-like ears, a pinched
horn section and coarse dark hoof walls remain. Shared lighting/shadow bands
are visible in reference and candidate; no geometry or albedo change here is
claimed to repair the stage lighting.

## Exact scope and geometry

Only `tools/build_rural_goat.py` and `shaders/goat_details.gdshader` change
product source. Additive pure-coordinate tests and this task's own records
support the proposal. There are no changes to the connected voxel-remeshed
anatomy, nasal bridge, eyes, nostrils, mouth, beard, tail, coat palette shader,
bone IDs/rests, attachment marker, physical body, gait, existing QA or workflow.

### Horn ring frames

The old general tube changes its reference axis when `abs(tangent.y)` crosses
0.94. For these exact thirteen horn centres that rotates corresponding adjacent
ring directions64.2804728degrees on the left and115.7195272degrees on the right.
Connecting the same radial index across that jump twists the wall, matching
the observed pinch. This is source geometry evidence, not a rerendered fix.

The new horn-only coordinate function projects the previous radial direction
onto the next ring's normal plane. It retains thirteen centres, twelve sides,
the original curved centreline, radii, buried root, tip and head weighting. The
general tube remains unchanged for every other feature. No additional horn
triangles are introduced.

### Ear bowl and taper

The old leaf spans globalZ and therefore presents its thin edge to the frontal
camera. The proposal uses eight samples of a smooth cubic spine and an
orthogonal local frame whose bowl opens obliquely forward/up. Seven samples
span each ring. Its closed inner/outer surfaces are4–7.5mm apart and retain a
rounded rim, narrow tip and the existing triangle-derived buried root. Left
and right geometry mirror with corrected winding; original ear bones/rests
remain. The existing alpha-as-material-region convention stays on the opaque
coat surface; no shader opacity, new texture or surface is added.

### Hoof upper wall and keratin response

One intermediate eight-vertex wall ring is added at46mm. The original bottom
ring and all64 unique bearing points, the14mm bevel, existing cloven gap, rigid
lower-bone weights and102mm coronet height remain. This does not solve the
separate gait sole-tilt finding. Subtle authored vertex pigment lightens the
upper rim and introduces restrained vertical wall variation. Roughness/specular
change only for the existing hoof/dewclaw channel pattern; the eye response and
existing mouth/nostril albedo remain. There is no per-fragment noise, texture
lookup, transparency, new material or draw call.

## Triangle budget

| Component | Frozen mesh02 authored triangles | Proposed authored triangles | Delta |
| --- | ---: | ---: | ---: |
| Two ears |328|440|+112|
| Eight cloven toes |480|608|+128|
| Two horns |616|616|0|
| All other geometry |9902|9902|0|
| Projected whole asset |11326|11566|+240|

The projected total is434 below the unchanged12000 cap. This arithmetic is
based on pure component topology and the actual prior export. Actual export
triangles, indexed vertices, bytes, materials and hashes remain unknown until
a fresh explicitly allocated Blender run. The unchanged exporter asserts the
cap, and the strict decoded contract must separately verify it and all15 bones,
two opaque surfaces, no blendshapes and exact original bearing/rest data.

## Actual source checks and required next evidence

Four pure Python regressions have actually passed. They examine the executed
authored coordinate functions without importing Blender: closed oriented
manifolds/positive volume, preserved horn centre/radius planes with no adjacent
reference-axis jump, mirrored thick ear coordinates and frontal span at both
ideal symmetric roots and the two real frozen-manifest roots, every original bearing
vertex, and the exact component triangle delta. These are neither generated
GLB validation nor native visual acceptance. Closed oriented edges and positive
volume do not prove absence of all self-intersections. The original rendered
attachment and visual bowl checks remain necessary. No GDScript parser or engine ran.

After review of the exact published source and an explicit named generation
slot, use the original180s Blender child/30s cleanup controller. Preserve every
before/after output and failure. Then validate actual GLB, manifest, provenance,
material tags and immutable skeleton/soles before requesting a separate private
import. Repeat the full original posed comparison, retain every original
motion/contact/turn/lifecycle/behavior/fullmain gate including80 refuge frames,
and inspect actual rendered movement. Do not reuse1ad8 cache as proof of this
successor, change original tolerances or infer A35 cost from software rendering.

The existing beard, small proud nostril details and weak whole-body palette
contrast remain visible future review items; they are not silently marked
fixed by this deliberately bounded successor. No owner action is required.
