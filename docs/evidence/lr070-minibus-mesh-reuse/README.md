# LR-070 · Reuse existing Rohbalad mesh sections, not prebuilt scenes

**Scoped native geometry verified; one preliminary paired route, wider acceptance pending.** Exact [fleet #38](https://github.com/Khayom1/orom-game/pull/38)
`f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8` is the only parent.
[Rejected async prefab #47](https://github.com/Khayom1/orom-game/pull/47)
and [rejected descriptor #51](https://github.com/Khayom1/orom-game/pull/51)
are not ancestors or inputs. No imported geometry, addition to export
templates, startup work, render-backend settings, new assets or on-disk cache.

The first real Rohbalad still builds its original art synchronously on the
main thread as it always did. It retains immutable meshes from that authored
work, as opposed to compiling work at startup or building a hidden vehicle.
The next real Rohbalad can reuse neutral glass, upholstery/steering, wipers,
lenses and wheel geometry. Paint-dependent shell and six separate movable
parts are cached only for the exact existing white and beige factory colors.
No arbitrary shade adds a paint entry. The cache is bounded to eight fixed
sections and seven painted meshes per finish (22 entries total). Each van
still has fresh scene nodes, doors and hinges, wheels, steering, wipers,
lights, collision, physics and audio. No mutable movement state belongs to
the shared mesh. Other 18 fleet instances and the old LAN fleet are unchanged.
This targets later cold streamed body work, not the first process-cold
class-load spike; both are measured separately.

[Godot 4.6 SurfaceTool](https://docs.godotengine.org/en/4.6/classes/class_surfacetool.html)
describes geometry deduplication and ArrayMesh construction.
[Godot resources](https://docs.godotengine.org/en/4.6/tutorials/scripting/resources.html)
distinguishes shareable data from scene nodes. The [BeamNG vehicle modeling
guide](https://documentation.beamng.com/modding/vehicle/vehicle-art/modeling/)
also cautions about loading more shared meshes than needed; individual
authored parts are reused here, not a common full-scene prefab. These are
public technical references checked on 2026-12-16, not asset/algorithm imports,
and not evidence of BeamNG fidelity.

## Exact initial native evidence

Tested exact candidate `6960a0fe5f4204114986f6e11935f02c95b126ed` with official Godot 4.6.3
and independently copied exact #38 art. **14/14** geometry/assembly checks
passed without warnings or errors: untouched shader/material properties and mesh
arrays, independent moving parts, no startup cached data, maximum 8 neutral
plus 7 white plus 7 beige sections, and **632,436 bytes** of raw retained
mesh buffers. This is a storage payload, not whole engine or GPU memory.
In the within-process author microprobe, warm white took 0.184 ms versus
35.806 ms original; do not use that context to claim a first-class load fix.

One clean cold A/B whole-Main run visited the same five exact bays in order
(ref → candidate). Both peak offline residency 2 and four legacy slots stayed
unchanged. The first-cold actor remained expensive, and scenario-dependent
incidental attachments differed eight total versus six, so no controlled
causation claim is made for changed whole-scene startup/traversal noise.

| Headless native CPU proxy | #38 reference | Candidate |
| --- | ---: | ---: |
| Main startup | 4.722 s | 3.393 s |
| Whole startup + route | 13.608 s | 10.507 s |
| Total native process elapsed | 16.448 s | 12.438 s |
| First process-cold targeted minibus attach | 151.733 ms | 122.865 ms |
| Targeted attach median | 32.823 ms | 1.570 ms |
| Wall frame p95 | 185.698 ms | 154.540 ms |
| Wall frame peak | 297.904 ms | 191.781 ms |
| Peak process RSS | 406,948 KiB | 405,432 KiB |

The first process-cold spike is **not solved**. This is one preliminary
pair, not repeatable ABBA acceptance, a controlled full set of incidental
admissions, a new drive/ownership/LAN run, or an A35 result. Preserve normal
gameplay and absolute tail gates before integration. See [native-geometry-and-first-pair.json](native-geometry-and-first-pair.json)
for exact receipts; this review is not an APK.

## Acceptance

1. Put the pristine reference file from exact #38 in
   `build/lr070-reference-minibus-art.gd` in the candidate's isolated checkout
   (for example `git show f5a17e69f716eb12f6d90bfa97c8aa8c53fa79e8:game/minibus_art.gd`).
   Run `qa/lr070_minibus_mesh_reuse_test.gd` with official Godot 4.6.3.
   The fixture checks both exact immutable source hashes and compares each
   mesh format, vertex/index array, effective material, transform, authored
   path, visibility and node identity against the original, over white,
   beige and arbitrary colors. Movement-node isolation and a bound on actual
   retained native geometry bytes are required. Microbench benefits alone are
   insufficient.
2. Copy the exact `qa/lr070_minibus_stream_trace_test.gd` into the base
   checkout's ignored `build/` as well. Run cold alternating A/B passes
   with identical imports, fresh profiles, `--headless --fixed-fps 24`
   and same pinned engine. The same five exact actual Main bays must attach
   in order. Synthetic visitor location starts disclose the benchmark scope;
   the world creates/settles/retires each real car normally, with no fictional
   spawns. Report first vs later target attachment, all incidental attaches,
   startup+traversal latency, wall cadence median/p95/peak, peak RSS and
   active body/cached data budgets. Reject any warning/error even if exit 0;
   do not accept shifting more cost to startup or increasing route tails
   materially, and repeat on meaningful variance.
3. The original `qa/passenger_minibus_test.gd`,
   `qa/fleet_parking_main_test.gd` and `qa/fleet_parking_driver_test.gd`
   must stay green: separate completed real input, LAN slot contract,
   streaming save and drive/board/return checks. Compare the exact combined
   build and physical Galaxy A35 separately. Headless timings are CPU proxies,
   not rendered FPS, GPU memory, Android release or BeamNG simulation parity.

Only the explicitly reported geometry and first paired route are verified.

## Aligned-repeat fixture: clean A/B, mixed route result; not accepted

The initial pair above remains unchanged. A follow-up runs the same five
normal target bay arrivals but waits for the real nearby auxiliary sedan in
Sarband and Chashmasor before moving on; Bogiston requires only its actual
minibus. These eligible cars were incidental in the preliminary pair. The
fixture now requires the same target and auxiliary IDs in each phase, checks
the auxiliary class is really sedan, keeps all normal world admission work,
and rejects either missing or unexpected activations, including during the
post-arrival physics frames. It never disables a car or inserts an artificial
vehicle. The measured first class cold, first beige, white at a different
site, and returning-palette attaches are separate; total time includes the
auxiliary admissions. Both sides run the same script unchanged.

Exact aligned fixture `f986268abe3e06621c44c93e4842e29753e5c729` ran one fresh reference →
candidate pair; two processes exited 0 with no native errors or warnings.
Both admitted **five target minibuses plus three required actual auxiliary
sedans** and peaked at two resident parked extras. The per-phase IDs match
exactly; the relative attachment order still differed at Sarband (first
stock sedan before/after the minibus), a plausible source of timing variance.
Original nonaligned A/B and 14/14 exact geometry evidence remain intact.

| Aligned phase / metric | #38 reference | Candidate |
| --- | ---: | ---: |
| First process-cold minibus | 114.696 ms | 133.406 ms |
| First beige after white | 25.465 ms | 11.474 ms |
| Known white finish at new site | 36.001 ms | 1.399 ms |
| Beige return | 28.344 ms | 1.712 ms |
| White return | 37.967 ms | 1.955 ms |
| Overall Main startup + travel | 11.802 s | 12.294 s |
| Whole process elapsed including teardown | 14.373 s | 14.215 s |
| Main process frame-wall p95 | 153.511 ms | 156.754 ms |
| Main process frame-wall peak | 239.318 ms | 239.347 ms |
| Peak process RSS | 406,120 KiB | 420,224 KiB |

This independently retains the warmed-section attach improvement, while the
important aligned route p95/total/RSS and first cold are **not proven improved**.
Do not promote. Reverse-order repeats, then original 21/7 plus actual driving,
stream unload/save/reload and LAN contract checks are separate gates; none is
claimed for this new candidate yet. [Raw aligned A/B receipt](aligned-main-first-pair.json)
includes exact actor timing and all actual incidental work. Headless CPU
wall intervals are not Android frames or thermal measurements.
