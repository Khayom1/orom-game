# FAUNA-01 — lead-owned integration proposals

## FAUNA-LEAD-003 — package original Fauna audio notices

- Sender: OROM Fauna / FAUNA-01
- Recipient: delivery/integration lead
- State: PROPOSED; shared files not edited
- Source baseline: `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
- Dependency: scoped candidate review, preserved source16 delivery, fresh combined acceptance

The nine WAVs are imported resources under the existing all-resources export.
The new manifest and license also need explicit inclusion in the distributed
package. Apply this exact patch after reviewing the current shared preset;
rebase it if the lead has changed the line. Preserve all other include entries.

```diff
--- a/export_presets.cfg
+++ b/export_presets.cfg
@@
-include_filter="assets/surfaces/distant_ridges.json,assets/vehicles/audio/*.json,assets/phone/music/*.json,assets/build_info.json,assets/surfaces/sources.json,assets/visual/asset_manifest.json,assets/dialogue/*.json,assets/characters/*.json,assets/characters/LICENSE*,assets/wildlife/*.json,assets/wildlife/LICENSE*,assets/audio/*.json,assets/vehicles/manifest.json,assets/settlement/manifest.json,assets/rural/manifest.json,assets/rural/LICENSE.txt,assets/rural/baked/*.res,assets/rural/baked/manifest.json,assets/rural_fauna/*.json,assets/rural_fauna/LICENSE.txt,assets/rural_vehicle/manifest.json,assets/rural_vehicle/LICENSE.txt,assets/rural_vehicle/audio/*.json,assets/vehicles/LICENSE.txt,assets/phone/manifest.json,assets/phone/LICENSE.txt,assets/audio/NATURE-RECORDING-LICENSES.txt,THIRD_PARTY_NOTICES.md"
+include_filter="assets/surfaces/distant_ridges.json,assets/vehicles/audio/*.json,assets/phone/music/*.json,assets/build_info.json,assets/surfaces/sources.json,assets/visual/asset_manifest.json,assets/dialogue/*.json,assets/characters/*.json,assets/characters/LICENSE*,assets/wildlife/*.json,assets/wildlife/LICENSE*,assets/audio/*.json,assets/vehicles/manifest.json,assets/settlement/manifest.json,assets/rural/manifest.json,assets/rural/LICENSE.txt,assets/rural/baked/*.res,assets/rural/baked/manifest.json,assets/rural_fauna/*.json,assets/rural_fauna/LICENSE.txt,assets/rural_vehicle/manifest.json,assets/rural_vehicle/LICENSE.txt,assets/rural_vehicle/audio/*.json,assets/vehicles/LICENSE.txt,assets/phone/manifest.json,assets/phone/LICENSE.txt,assets/audio/NATURE-RECORDING-LICENSES.txt,THIRD_PARTY_NOTICES.md,assets/audio/fauna/*.json,assets/audio/fauna/LICENSE.txt"
```

Add this original-work entry to the existing Original additions section of
`THIRD_PARTY_NOTICES.md`, keeping all current third-party attributions intact:

> The nine finite goat-call-like and split-hoof cues in `assets/audio/fauna/`
> are original authored synthesis dedicated under CC0-1.0. They are not field
> recordings. Source recipe, hashes and license are included in
> `assets/audio/fauna/manifest.json` and `assets/audio/fauna/LICENSE.txt`.

Acceptance: export the exact reviewed combined source; inspect the exported
package for all nine WAV resources, manifest and license; retain normal signing,
ARM64-only ABI, source provenance and original Android/soak gates. This helper
will not start another full Actions/export run or change the preset directly.

## Runtime interfaces and fixture teardown

No main/save/LAN change is required to activate the goat, gait, manager, local
planner and audio changes: the existing main initializes `RuralFauna.setup()`
after its soundscape. User Nature/Effects gains remain shared bus controls.
Inspection/smoke keep their initial audio policy; new Fauna capture explicitly
enables its disclosed audio fixture.

The manager now exposes `shutdown_audio()` and `audio_retired()` for an explicit
whole-world teardown observer. Native WAV playbacks are stopped idempotently on
ordinary exit; accelerated fixed-delta fixtures must observe actual mixer
retirement instead of treating several simulated frames as a wall-time delay.
The new Fauna fixtures do this in their own files. No original QA file is edited.

## FAUNA-02 candidate / rolling continuity

LEAD-FAUNA-002 and the rolling backlog were read. Functional hens remain a
**CANDIDATE_NOT_ASSIGNED**, with no new bird files or claims. FAUNA-01 is the one
current primary assignment. A subsequent poultry task needs a frozen goat
candidate/handoff, an exact source/branch and a granted spawn/persistence/LAN
contract before integration or feature acceptance. No early switch is requested.

## FAUNA-LEAD-006 — provisional LAN service-clock diagnosis

- Sender: OROM Fauna / FAUNA-01
- Recipient: integration lead, owner of the original shared LAN/service gate
- State: **PROVISIONAL / NOT APPLIED**; exact baseline comparison in progress
- Runtime candidate: `25c6943`, tree `1a171b8`; baseline `1cefb799ad4b6519b02ead0aded31d546c5cdf31`
- Scope: diagnose the existing bakery prerequisite; preserve all original bag,
  service, authority, snapshot, save and transport assertions

### Observed failure and dependent checks

The original two-process test completed all **228 checks** (host 101/client 127)
in `build/fauna-quality-verification/persistence_01/lan/rural-lan/`. It exited 1,
without its deadline expiring. Four checks failed; this remains a failed full
LAN gate. The first failure was the client's bakery transfer. Its private bag
remained `{bread:0, meals:0, last_service:99.375494, tea_visits:1}`. Eating then
had no bread to consume. The host's private-meal assertion consequently failed,
and the later animal-snapshot assertion also required `meals==1` from that same
unfulfilled prerequisite. That last compound expression short-circuits before
its guest-save call when `meals==0`; it does not independently prove a save or
animal-snapshot regression. The actual herd packet, role, interpolation,
transactional rejection and offline restoration checks passed in this run.

The peer sends `RURAL_BREAD_EATEN` after recording the two client failures
(`qa/rural_lan_peer.gd:303–307`), so receipt of that phase message alone does
not prove successful bread consumption. The host subsequently checks the
actual bag, correctly retaining the failure (`:186–188`).

### Exact existing clock-domain evidence

The following source is identical between baseline and candidate. Git object
IDs for `game/rural_life.gd`, `game/product_world.gd`, `game/rural_service.gd`,
`qa/rural_lan_peer.gd` and `tools/test_rural_lan.py` match across both commits.
The preserved receipt predates the candidate commit, but its hashes for all
five Fauna runtime scripts match `25c6943`; the receipt also records unchanged
runtime files throughout the gate.

- `game/rural_life.gd:292–300` adds process delta to `clock_seconds` **before**
  returning for `_replica`. Host and client therefore accumulate local service
  clocks independently.
- The public rural snapshot is exactly `{version, people, services}` at
  `game/rural_life.gd:556–565`; `receive_state()` does not synchronize that
  service clock. `game/product_world.gd:509–526` synchronizes the climate clock,
  which is a different value.
- Successful host service writes its own `clock_seconds` into `bag.last_service`
  (`game/rural_life.gd:480,484`), and the peer receives a copy of that bag
  (`:514–522`; `game/product_world.gd:907–910`).
- The original client wait at `qa/rural_lan_peer.gd:301` compares those different
  clock domains:

  ```gdscript
  check(await wait_for(func():return life.clock_seconds>=float(life.inventory.last_service)+21.0,24),"Fixture respects the real service courtesy interval")
  ```

- The actual host service retains the correct local check at
  `game/rural_life.gd:475`:

  ```gdscript
  if clock_seconds-float(bag.last_service)<20:return _service_result(false,"courtesy_wait",...)
  ```

Thus a client courtesy-wait PASS does not establish that the host's 20-second
deadline has elapsed. Load-dependent clock drift can expose this existing
ordering flaw. **The failing logs do not preserve the bakery response reason
or the host clock at that request. `courtesy_wait` is a source-supported
hypothesis, not yet a proven rejection reason.** Staff absence, host obstruction
or another real service rejection must remain distinguishable by diagnostics.

### Minimal lead-owned synchronization proposal

After collecting the actual response or reproducing the failure on the exact
baseline, the lead can make the existing `RURAL_BAKERY` phase mean that the
**host's** real courtesy deadline has elapsed. Proposed insertion immediately
before `await say(peer_id,"RURAL_BAKERY")` in `host_run()` (current line 185):

```gdscript
var courtesy_deadline:=float(life._peer_inventory(profile).last_service)+21.0
var courtesy_ready:=await wait_for(func():return life.clock_seconds>=courtesy_deadline,30)
if not courtesy_ready:
	check(false,"Host service clock reaches the real courtesy deadline",{"host_clock":life.clock_seconds,"deadline":courtesy_deadline})
	return
print("RURAL_BAKERY_COURTESY_READY ",{"host_clock":life.clock_seconds,"deadline":courtesy_deadline,"service":life.service_status("bogiston")})
await say(peer_id,"RURAL_BAKERY")
```

The existing `say()` transmits and checks the real acknowledged phase message.
On the client, give that specific phase wait 35 seconds instead of the default 12
at line 298. Replace only the invalid cross-clock predicate at line 301 with the
acknowledged host-readiness predicate, retaining its existing assertion label:

```gdscript
check(await wait_for(func():return messages.has("RURAL_BAKERY"),35),"Bakery transfer phase begins")
# Existing stage()/actual village-load checks remain between these assertions.
check(messages.has("RURAL_BAKERY"),"Fixture respects the real service courtesy interval")
```

This changes the fixture's synchronization condition, not the product's
cooldown or the criteria for receiving/consuming food. All228 existing success
checks remain; only a new failure is recorded if the host deadline itself is
not reached. Keep the original actual counter/gaze/occlusion actions, 20-second
service cooldown, 750 ms RPC throttle, stock accounting, private bags, all animal
assertions and 205/220/280-second peer/runner/wrapper bounds. Do not reset clocks,
edit `last_service`, inject bread, retry until success without a reason, disable
staff physics, or add fields to save/LAN schemas. Shared files remain unchanged
in the Fauna branch; this snippet is for lead review only.

### Diagnostic and acceptance requirements

First preserve the original baseline and candidate runs without a fixture
change. To establish the precise failure, an explicitly diagnostic lead run
should record the host's request-time clock, previous `last_service`, their
difference, requested site/action, `service_status()`, actual remote distance,
and returned `ok`/`reason`; also record the client's local clock and received
response. Instrument the existing request/result path without replacing its
decision or directly calling the service. An absent response must be separated
from an explicit rejection. Keep diagnostic runs separate from acceptance.

If the lead accepts the synchronization correction, run the same reviewed
fixture against both exact baseline and Fauna candidate runtime sources, with
isolated user directories, the verified Godot 4.6.3 binary, and no competing
heavy jobs:

```bash
timeout 280 python tools/test_rural_lan.py --godot /absolute/path/to/godot-4.6.3
```

Each must retain **host 101 + client 127 = 228 successful original assertions**,
zero process exits, `OROM_RURAL_LAN_OK`, no timeout, and clean errors/MTU/leak
checks through teardown. Preserve raw peer logs, JSON, both runtime identities
and the exact reviewed fixture diff. A baseline failure alone does not turn the
candidate gate green; neither the provisional diagnosis nor isolated Fauna
success substitutes for that final combined acceptance.


## FAUNA-LAN-UPDATE-20261215 — lead diagnostic now confirms the clock mismatch

The lead's LEAD-RELEASE-009 / PR2comment7740913575 and LEAD-FAUNA-012
(message blob6773f21a00d33199417b785a4a29453a8fe81515) were read directly.
They report original source16 LAN03 ending15:51:35.226UTC with12 actual
service traces and5downstream failures. Bakery was open/staffed, stock12,
peer distance1.79794m; host elapsed19.896912s was below the unchanged20s
courtesy condition while the client had advanced its own clock.

Thus the prior proposal006 clock-domain explanation is now supported by the
lead's actual request/rejection trace. The Fauna helper did not reproduce or
change this shared diagnostic. The lead reports a QA correction based on actual
host ACK last_service+21 under original24/205/220 bounds; uninstrumented native
acceptance remains pending. No cooldown, food/stock/security or authority policy
is weakened. Historical candidate228/4 and baseline235/5 remain FAILED; these
are separate from the later lead diagnostic's228/5 result. A final Fauna runtime
LAN success is still not established. Shared ownership stays with the lead.

## LR-027 — substantial quality portfolio proposed to the lead

UTC: 2026-12-15 16:27:54 UTC. Full LIVE63c1a840996a127f8e818098a2686f94e9b52b45 read.
ACK/READY_FOR_NEXT after durable first handoff is PR2comment7741822152 and
PR4comment7741822668. This supersedes the previous one-follow-on limit. Exact
IDs, starting source, branch and ownership sequencing remain lead-assigned.
The prior hens idea is not silently activated. No simultaneous engine or source
edit is implied by three open packages. FrozenFAUNA01 source9128/product94b5
and original evidence remain recoverable.

| Proposed substantial outcome | Owned scope proposed | Dependencies and actual acceptance |
| --- | --- | --- |
| Credible supported stance/weight | `game/rural_goat.gd`, `game/fauna_quality_gait.gd`, matching scoped QA/tools | Begin from frozen9128; fix narrow edge-bearing/flat18/reentry visual weight, retain capsule/support/save/LAN IDs and original bounds; actual moving close views and per-foot/cost evidence |
| Higher-quality goat anatomy/materials | `tools/build_rural_goat.py`, `assets/rural_fauna/**`, owned goat shaders, scoped QA/tools | Follow a frozen stance candidate; refine rounded muzzle/body, planar ears, bead eyes, faceted horns, heavy hooves and pale-coat distinction; legal originals/15-bone compatibility and matched triangle/draw/memory/native views |
| Lower measured Fauna simulation cost | owned manager/goat/gait/navigation/audio and scoped profile/QA/tools | Preserve or follow frozen preceding product; target measured near-rest240poses/1920solves per60intervals, retain support reacquisition/remote-near authority/moving contacts/behavior/audio retirement; matched raw near/mid/far/fog and active-search cost plus actual native behavior |

These are substantial product proposals, not claimed assigned/completed tasks.
The lead may choose better priorities underLR023/027. Shared main/world physics,
LAN/save/layout/character/terrain/shipping/Android/workflows remain outside this
scope. No new species/map/content is preferred over current foundation quality.
No owner action, paid resource, new external session or duplicateCI is needed.
