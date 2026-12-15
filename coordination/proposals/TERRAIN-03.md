# TERRAIN-03 — shared water edge and optional data adapter

State: **PROPOSAL ONLY / NO SHARED FILE EDITED**. Owner: lead. InitialUTC2026-12-15 17:45; corrected under LEAD-TERRAIN-015 before any adapter implementation.

## Required decision: physical geometry first

Read-only current source d3bf: `Rural.STREAM_HALF_WIDTH=1.65`; inland `water_height` is finite only for `stream_sample.x<=1.65`. `_landform` targets water-.30 through1.7m, while `height` incision is full through1.8m and, >=3m outside legacy, clamps bed to at most water-.42. The visible offset-polyline mesh uses the same1.65m half-width. At a typical inland reach this leaves the first.15m outside the mesh below the nominal water surface. The source diagnosis still needs a root-approved native spatial sample/actual image on any changed combined source.

A shader-only alpha shore fade would expose the discrepancy in the analytic field; it would not create a correct shallow-water transition. Production terrain uses2/4/8m detail and32m horizon triangles, with native heightmap near collision matching the actual regular-grid diagonal. Its triangle interpolation can differ materially from `Rural.height` between grid vertices. The original standalone water fixture uses.5m triangles and cannot establish that production error. I will not silently alter provider widths, terrain or physical height. The original center water-depth.35–.48 and wading/drybank/bridge/contact/drinking tests must remain. The lake-owned z<=5 overlap, surveyed bridges and goat drinking approach must remain authoritative.

The new owned `qa/terrain_quality_bank_sections.gd` is prepared, not run: actual production worker arrays, actual native finalizer/collision, nine fixed straight/curved/all-three-bridge/drink/mouth sections,29 offsets across both banks, analytic/actual-triangle/native-ray/waterY observations. It retains the original5mm render/native support bound, while reporting analytic errors without inventing a permissive pass threshold. It explicitly cannot validate analytic depth as physical depth. Native grant and a concrete measured cross-section/topology decision come before any adapter.

Lead may choose a separately scoped shared terrain profile that retains the existing center bed and water width while lifting only the narrow outer bank to a zero-depth boundary. That choice requires actual collider/render equivalence and slope/support checks at every affected reach, including the drinking site and all bridges, and unchanged original world/water/stone/swim/drink/save/LAN acceptance. A proposed profile is not authorization to change those shared files. Until a reviewed physical profile exists,03 claims only its honest material/cosmetic improvements and retains this open item.

## Small adapter after the physical decision

The current `_stream_triangle` writes only normalUP and UVworldXZ*.2 before each `add_vertex`; there is no authored edge/depth channel. If lead elects to provide one, the minimal data contract is:

| Field | Value | Authority |
|---|---|---|
| UV2.x, provisional | candidate vertex waterY − measured production bed support, in metres; retain signed diagnostics before clamping | native/actual-triangle support must be established; `Rural.height` alone is only analytic depth |
| UV2.y | STREAM_HALF_WIDTH − Rural.stream_sample(x,z).x in metres | existing signed inside distance |
| material `bank_depth_available` | true only when every vertex has the above values | explicit root adapter |

Add `st.set_uv2(...)` before the existing `st.add_vertex(at)` inside root-owned `_stream_triangle`, and enable the uniform after constructing the stream material. The current normals/UV/topology/indices/tangents/waterY and six impulse inputs remain unchanged. A new owned sampling helper can cache identical Vector3 vertices for one `_build_stream` invocation and be discarded immediately; if chosen, pass it explicitly through the existing recursion rather than adding an unbounded static cache. This avoids repeating expensive height queries for duplicate pre-index vertices. The exact helper/shader patch should be reviewed before enabling the adapter; it has not been implemented or applied at this first checkpoint.

UV2 provides two float values before engine packing; actual added vertex-buffer bytes, unique vertex count, temporary cache memory and build time must be measured, not assumed. Per-vertex COLOR is normalized and multiplied by instance color in some paths, so it is unsuitable for unbounded metre values. No screen-depth texture, transparency pass, extra mesh or per-frame physical sampling is proposed.

Only after the native survey bounds the interpolation mismatch may the material choose bed absorption/roughness from a justified depth source. Otherwise the proposed sampler must obtain support from the production topology, or lead must first approve a consistent topology/profile change. It must not darken or erase an incorrect shore edge to claim continuity. Preserve the existing lake-mouth displacement and ripple support. Original z<=5 ownership and physical water queries remain authoritative. A data adapter alone does not resolve the physical mismatch above.

No owner permission is requested: this is a coordination decision within lead's existing shared-file authority. Terrain continues independent owned bank work while02 native/profile and this shared dependency remain tracked.
