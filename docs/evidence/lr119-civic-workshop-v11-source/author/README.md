# LR-119 · Чашмасор workshop v1.1

**Detached J2 source correction. No live service, appointment, repair, or handoff.** The original v1 author and independent peer packets are immutable. This version changes one prospective inert fixture only. Nothing is mounted or connected to the stock scene.

The original combined workshop/teahouse remains at (309, 92, 1554). Сомон is the mechanic; Нигина hosts tea. Generic stock `open` can still be true for tea alone, without a mechanic. The schedule is 09:00 to 17:30 exclusive in game time, subject to modeled presence and the original worker shelter thresholds. Neither staff identity nor timing grants a repair. No placement, recording, gameplay, vehicle, tool, price, access, or profile behavior was changed.

### Symbolic source correction

- **No overlapping footprint claims.** Each physical role has its own fixture-only body label and original roster identity. A reused label, coincident or overlapping worker footprints, or an observer overlapping either active worker now holds. The XZ comparisons use the stock resident radius .30 m, stock player radius .29 m and a conservative .025 m pad per body. Vertical offset cannot buy overlap clearance in this single-level fixture. This checks only the modeled actors, not all real people. The stock nominal LOS mask 17 does not include normal resident layer 4.
- **Same-cut modeled ground and body volume.** The standing observer, support point, support normal, enclosing volume and LOS record must agree with the same exact labeled capture/frame/site/world/life binding. A foot point must be near the observer's feet and the source slab datum, must have a finite near-up unit-like normal, and must keep the padded horizontal body within the source slab footprint. The supplied box bottom equals that modeled support level and its sides and top must contain the recomputed .29 m-radius, 1.74 m-tall standing observer with pad. Remote or floating “ground clear” labels, too-small boxes and boxes outside this reference cannot pass. The mechanic and tea host at the work-marker classification must similarly stay inside the reference slab with the stock 1.70 m resident height.
- **No degenerate or borrowed LOS.** The candidate recomputes both endpoints at stock vertical offset +1.2 m, validates mask 17 and the stock 2.6 m reach, and requires at least .10 m horizontal separation from the counter. Coincident endpoints, a merely vertical segment, near-zero separation, wrong endpoints and another cut's labeled result refuse. This does **not** run a ray or confirm actual clearance under the roof, around a door or through furniture.
- **No fabricated freshness.** ABI /2 requires explicitly different `before` and `after` view roles. Passing the same dictionary or older /1 views cannot satisfy it. Equal records with fresh-looking labels are still only data agreement, not opaque capture authority. A consistently relabeled old pair can at most produce `symbolic_inquiry_geometry_only`. Every result explicitly holds producer authority, live-source attestation, observed freshness and handoff. All existing booking, pricing, repair, mutation, payment and reuse flags remain false.

The reference is not invented accessible space. [Settlement's authored physical foundation](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/settlement.gd#L274-L299), transformed by the [original site root](https://github.com/Khayom1/orom-game/blob/b4b69a392ca76e466fcdce5cdce02d6bed38a5a1/game/settlement.gd#L192-L203), gives a 92.0 m top and x 301.75–314.45 m / z 1547.75–1560.25 m reference rectangle. The existing shell's flat ceiling underside contributes an upper numeric reference of 94.85 m, not proof the whole rectangle is an accessible room. The art finish is not an observed collider. The fixture-only floor band ±.02 m, sole gap 0–.06 m, XZ sole mismatch ≤.04 m and conservative pads intentionally leave uncertain cases held. Neither footprint containment, matching labels, a box declared empty nor a calculated segment verifies a physical support RID, complete floor coverage, current crowd, doorway, obstacles, or occupancy.

### Evidence

The exact v1 reducer reproduces the five peer residues. Version 1.1 holds its zero-length LOS, two co-located workers, observer/worker overlap, raised observer and literally reused old pair. A consistently relabeled old pair remains symbolic only and expressly not fresh or handoff-ready. Additional tests cover inflated and undersized boxes, height and floor bounds, near-contact radii, role labels, changed and stale cut records, original timing/weather, and source/no-writer invariants. This is author evidence, **not** a new independent review.

```sh
set -o pipefail
python3 -IB verify_v1_1.py --author "$V1_AUTHOR" --peer "$V1_PEER" \
  --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT_DIR" | cmp - source-replay.json
python3 -IOB verify_v1_1.py --author "$V1_AUTHOR" --peer "$V1_PEER" \
  --stock-git "$EXACT_90_BARE" --parser-dir "$GDTOOLKIT_DIR" | cmp - source-replay.json
```

No Godot, native scene, real route, vehicle repair, profile, save, J3/J4, APK, CI or publication was used. A separately reviewed, authorized live producer would still have to bind original actor/body and support, full current obstacle space, nondegenerate live LOS, trusted phase and independently proven freshness. This cut does not supply it.
