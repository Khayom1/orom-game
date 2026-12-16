# LR-116 / J2-113-B: independent review of the historical first household projection

**HOLD.** This is an offline source audit and a separate scalar precision guard. The archived v2 input, stock tree and all named cross-cuts remain unchanged. Neither this package nor a successful audit gives runtime, save, placement, world or release authority. No Godot process, asset import, real/legacy player data, native physics, network game, installation, or remote writes.

## Findings

- The public #90 source at `b4b69a392ca76e466fcdce5cdce02d6bed38a5a1`, tree `c22088d6472efbd1a9651ac522fd330dc6aa524b`, and separate [roster at a627ebdb](https://github.com/Khayom1/orom-game/blob/a627ebdb6170a6ca4a9e1199e1f8f0f4a6353f1e/assets/population/roster.v1.json) bind only two existing working adults in this cut. GitHub returned roster blob `7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0`. The local archive is matched by Git blob and SHA-256. Historical owner cut in the probe is a data pin only.
- Рустам: bed 1 → staff, 07:30 to before 16:15. Мавлуда: bed 2 → assistant, 09:00 to before 16:30. These are request intervals from the intersection of the routine and bakery hours, not observations. Stock requires separate arrival, proximity, matching work goal and scheduled opening. Neither minor has a body, own bed or school in this evidence. The remaining 155 IDs were refusal controls, not simulated.
- Six directed source graph paths (125.67545878–132.15977081 m), 168 comparisons to named static review extents (minimum 7.175 m to provisional p029), and 247 unique corners across three analytic terrain grids agree. Terrain is 34 m, graph anchors 34.02 m. The unarmed v3 junction at (−250,789.6) is shared, not clear space. No whole-world or combined-cut admission. Near navigation separately checks dynamic A*, final-step sweeps, vehicles and doors.
- The bakery staff point is 0.31622777 m horizontally from the solid counter box: +16.22777 mm versus the 0.30 m **final-step query**, −108.77223 mm versus the 0.425 m **hypothetical parcel allowance**. Neither is an actor-body measurement or a physical pass/fail. For the previously activated site and a lone observer at (−388,800) without pins, the bed chunk is 68 m away but the work chunk is 132.2422 m away, outside 80 m physical and 96 m retention distances. Near status does not guarantee retained ground.
- Archived author replay (519,120 samples / 105 controls) reproduced byte-for-byte under both isolation modes with standalone grammar parsing. Independent expected results cover 1,290,240 scalar samples, 1,008 exact response envelopes, 60 invalid float samples, nine prohibited script variants, ten broken route variants and all eleven one-byte cross-cut changes. This tests the author's pinned scalar interpreter against an independent oracle, not the engine. Actual command checks returned 16 valid holds, 51 invalid refusals with no output, and a separate refusal of a symlink to a valid synthetic packet.
- **Precision finding:** the original JSON decoder accepted six further decimal edge forms as rounded inert advice (exit 3). Two were outside [0,1], one underflowed to zero, and three fell back to their exact severity thresholds. No action became possible. `strict_probe.py` checks exact decimal range and whether converting to float preserves the relation to 0, 1 and the applicable threshold. `strict_recommend.py` uses the validated object from the same bytes and independently checks the output. It rejected all six plus four extra malformed probes with exit 2/no stdout, and emitted six expected holds with exit 3. These are a separate offline adapter, not a change to frozen v2. No automatic re-opening of a supplied path.

## Reproduce

Use Python 3.10+ and /usr/bin/git, a trusted, read-only, complete stock object directory and the exact archived v2 plus related inputs under their original relative names. Set SHARED and STOCK to those locations. Run from this package:

    set -eo pipefail
    sha256sum -c SHA256SUMS
    for mode in -IB -IOB; do
      python3 "$mode" audit_routine.py --shared "$SHARED" --stock-git "$STOCK" | cmp - review.json
      python3 "$mode" test_adapter.py "$STOCK" "$SHARED"
    done

The audit creates its own ephemeral synthetic data and test copies under this folder, or under a dedicated --scratch location. A --read-only-subset run omits the CLI section and intentionally differs from review.json. To repeat the author's separate grammar-inclusive replay, also set PARSER to the archived standalone gdparse installation and TMPDIR to an empty scratch location:

    A="$SHARED/orom-lr106-resident-routine-v2"
    for mode in -IB -IOB; do
      python3 "$mode" "$A/verify_routine_v2.py" --stock-git "$STOCK" --shared "$SHARED" --parser-dir "$PARSER" | cmp - "$A/handoff/replay.json"
    done

The optional adapter expects one **synthetic** archived v2 scalar packet on stdin and only knows this exact frozen source. The audit returning 0 means its checks reproduced, not that gameplay can run. The physical/whole-world state remains HOLD.
