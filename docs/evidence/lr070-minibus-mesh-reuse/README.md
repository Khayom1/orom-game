# LR-070 · Reuse existing Rohbalad mesh sections, not prebuilt scenes

**Isolated source candidate; not yet native verified.** Exact [fleet #38](https://github.com/Khayom1/orom-game/pull/38)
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

No verification result is inferred from this passing source review alone.
