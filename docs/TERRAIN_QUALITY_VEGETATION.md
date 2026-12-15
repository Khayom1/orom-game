# TERRAIN-04 — authored rural vegetation candidate

State at 2026-12-15 18:20 UTC: **SOURCE IMPLEMENTED / NOT NATIVE OR ART ACCEPTED**.

Lead016 activated this already assigned package after ACK048. The separate sparse checkout `/home/agent/orom-terrain-04`, branch `parallel/orom-terrain-vegetation`, starts at frozen03 `2653af23ab81d90a36624dc390f40d8f81cebccc`. There are no assets, imports or engine processes in this checkout.02 `d3bf3bcb4d3e16728cd85087c41b1dae89dc6108` and03 remain immutable;02 original gameplay and four-view raw-cost verification keep first Terrain native priority. The latest observed resource grant is QUALITY030: Fauna alone receives one bounded03 import after the lead's actual18:15:29.863905 release. This is neither a clock-based permission nor a claim of completed vegetation acceptance.

## Actual source diagnosis

`rural_world.setup` currently creates one rural tree prototype with the original `Nature._tree_mesh(41508)`, width multiplier2.3, length multiplier1.55 and three details. The same three wood/leaf pairs serve the named30-tree orchard and all generic rural decoration. Nature's independently generated coastal Willows and shore shrubs are a separate source of instances. The existing named orchard keeps5x6 anchors,8m spacing, transforms scaled(.76,.78,.76), thirty(.26,2,.26) trunk boxes, six fixed-capacity color buckets, and two existing cheap far-mesh shadow batches.

The current close leaf length is .18–.31 *1.55 *.76, approximately21–37cm in the orchard, with a feathered willow-like branch arrangement. It is inaccurate to diagnose that scaled rural leaf as merely narrow. Existing leaves also carry positive root flex. The new candidate addresses the branching, close leaf scale and attachment semantics; it does not claim a particular Tajik cultivar or tree age.

## Original authored product

`game/terrain_quality_vegetation_meshes.gd` supplies `tree_lods(seed)`, `leaf_material()` and `ground_clump()`. It adds no runtime node, collider, instance, image, imported model or persistent recipe cache. A transient packed-array recipe supplies identical branch paths and leaf attachments for all three LODs. Four uneven scaffolds,28 secondary branches and56 terminal shoots support alternate broad leaves. Secondary and shoot attachments interpolate the actual parent polyline, rather than a different analytic curve. Embedded root flares and a capped, tapered trunk avoid a visibly open cylinder; actual terrain contact is still pending.

Near leaves have an authored pointed broad outline, shallow basal notch and folded surface. Their source length .072–.128m, combined with the retained orchard scale, gives roughly5.5–10cm leaves and3.5–7.9cm widths. This is a construction range, not a measurement of accepted pixels or a botanical reconstruction. Separate fine petioles, serration geometry, flowers and fruit are not claimed. Coarse proxies deliberately enlarge retained leaves to conserve coverage, while keeping their attachment coordinates. Those proxies require visible LOD testing before acceptance.

The original primary botanical references used for shape/scale, accessed15December2026, are [PlantNET / NSW Flora, Prunus armeniaca](https://plantnet.rbgsyd.nsw.gov.au/cgi-bin/NSWfl.pl?lvl=sp&name=Prunus~armeniaca&page=nswfl) and [Oregon State University, Prunus armeniaca](https://landscapeplants.oregonstate.edu/plants/prunus-armeniaca). Their descriptive ranges support broad, pointed leaves and a spreading crown. No image, text passage, texture or mesh from those sites is incorporated in the product. No origin/native-range claim is made.

The new opaque leaf shader uses the existing root_color/tip_color/wind_strength material interface. Every leaf's actual branch attachment has zero displacement; the two basal lobes are also pinned. Retained leaves use the same original-size wind attribute at every LOD, rather than increasing flutter with their larger far proxy. The source upper bound at wind_strength2 is sqrt(.028² +(.028*.43)² +.005²), about.031m, below the unchanged.25m orchard wind margin. This is a mathematical source bound; actual shader execution is pending. No alpha blend/cutout, texture fetch, emission, extra pass or zero-specular workaround is added. Existing bark material and its already licensed soil texture are retained by the proposed adapter.

Ground vegetation remains two curved blades and ten indexed triangles. It keeps the original size range, UV/wind/contact layout, four pinned ground vertices, one mesh and original grass shader/material. Native normals follow the curved geometry. Instance placements, density, culling, player trails and collisions remain the caller's existing responsibility.

## Budgets and unresolved visual work

The following are source-derived counts, **not native measurements**:

| Detail | Original triangles per tree | Candidate triangles per tree | Candidate leaves |
|---|---:|---:|---:|
| Near |12688|12013|2688|
| Mid |5380|4122|1568|
| Far |1634|1464|672|

All pairs remain indexed wood + leaf, three levels/six meshes. Near leaves use four triangles; mid/far use two. Far leaf IDs are a subset of mid, and mid a subset of near. LOD thresholds, hysteresis, camera selection, transforms, fixed buffer capacities and shadow ranges must remain unchanged. Fewer triangles do not establish reduced vertex bytes, allocator RAM, scene draw cost or FPS. The recipe uses packed arrays to avoid thousands of persistent dictionaries; transient construction and native allocation still need measurement.

Required acceptance still includes all of the following:

- Actual Mobile compilation and native geometry/buffer payload comparison, plus the unchanged original orchard buffer/transform/shadow/collider suite.
- Before/after full original scene walking views close/mid/far; actual moving transitions across25/75/190m; stable wind/shadows and roots on the actual terrain. A stopped screenshot cannot establish absence of popping.
- Leaf/crown readability in dry/rain/dusk/night, original terrain/contact/travel and weather contracts, and root-coordinated bird perch compatibility. Changed crown shape is not automatically compatible with a bird target.
- Actual same-scene source-bound frame distributions, instance/node/mesh/draw/texture counts, native buffer bytes and process/allocator RAM observations. Preserve all samples and failures. No A35 result, physical device frame rate or complete optimization claim exists.

## Additive native fixture, prepared but unrun

`qa/terrain_quality_vegetation_mesh.gd` refuses dummy headless and requires actual Mobile. It directly builds the byte-locked original Nature source (SHA25688f45ca7402181f6a7d3f253bc257e73e32915edb7ed9a5f2f695038d5ea457c) with the same rural multipliers and seed. It checks native indexed arrays, finite bounds/normals, outward nondegenerate faces, exact common attachment coordinates, deterministic reconstruction and original per-LOD triangle/native-buffer budgets. The ground mesh is compared to the actual original generated clump.

Native buffer payloads come from `RenderingServer.mesh_get_surface`, not an estimated bytes-per-vertex formula. The official4.6.3 implementation at [rendering_server.cpp](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/rendering_server.cpp), Git blobccaa6d09357978f81dfda4b9a268e94a0807099b, was inspected for the returned vertex/attribute/index/skin/blend fields. This payload is not allocator or peak process RAM. The fixture explicitly labels shader execution, art, walking and FPS as unproven. It requires a fresh absolute output and retains source hashes. No engine has run it.

A fresh lead allocation must approve a complete imported source and an owned-process wrapper before execution. Proposed geometry fixture bound:120s native/150s outer plus35s remaining reserve, official4.6.3/private Vulkan pinned as in02. The original orchard and larger visual/cost observations retain their existing bounds. No new runner is launched by these instructions.

## Shared adapter decision

The exact proposed root-only setup replacement is in `coordination/proposals/TERRAIN-04.md`. ACK048 initially described an orchard-specific adapter; source inspection exposed a real contract: the unchanged original orchard QA requires identical resources to the old assembly supplied with `world._tree_lods/_bark/_leaf`. Adding a second orchard-only bundle would break that contract and raise resident mesh counts. The proposed replacement therefore uses the current shared rural prototype, changing both orchard and generic rural broadleaf appearance. This tradeoff was explicitly sent to root in049; it is not silently applied. Coast trees and all bird sources remain unchanged.

No shared adapter, original test, asset manifest, world/water authority, placement, save/LAN, weather, Nature, rural_world or orchard_lod file is changed in this branch. Lead integration must update its shared source manifest and run the original gates. No merge, Ready transition, build/APK, external paid service or extra session is authorized by this checkpoint.

## Recovery and accounting

01 is complete/frozen and retains all successes and failures. Its two redundant local ZIP packaging copies were retired only under RESOURCE018, after complete verification; raw originals remain and full archives remain in Library. The exact durable retirement/restoration receipt is [OROM-TERRAIN-01-archive-retirement.json](https://chatgpt.com/library?file_id=libfile_d9d957b5049c81918845c8db332e93b3&account_id=bedc8365-da9d-43be-8bce-3927852174b6), version1, SHA2566fa46cc1ae0f1b6a70e6d78bdeeef15e27fd318de70d2fb65a2e2c15d6d7d642.235652316 file bytes were retired at18:04:05.348351UTC. This is measured filesystem relief, not proof of the SIGKILL cause or host-wide memory recovery.

02 retains its actual32-witness/111-pair/50-original-PNG image proof and immutable d3bf replay input; original native gameplay and600/630s raw profile are pending.03 retains frozen2653 and its actual-production topology/ray witness preparation; compilation, physical survey, art, motion and performance have not run. Shared bank height/width/topology/UV2 remains a root proposal. LIVE927041ed LR001–028 is accepted. No owner action is required underLR026.
