# OROM0.5 rural integration — working engineering checkpoint

## Source lineage

The starting0.4 state was200f89d7a3a46e84c674d93ce3d2e8aedd45a401.
Product0.5 at324d56bb9d17e9da0e01b87d25198626b3cd4d09 has independently
verified signed ARM64, native Android x86_64 input/phone/voice evidence, a real
native audio gameplay movie and software-renderer profiling. Village source
7b2860ff58b34dbeb6827a6265e8a276e228acd1 exposed a retained beach crowd
arrival regression; its Android build was correctly blocked. Source
8b9c6b2dd525649f27d14a4eff33bc956e1bf824 fixes the actual crossing avoidance
without changing masks, speeds, targets, timeouts or assertions. Its rerun49483302613 completed successfully. All four artifact ZIPs were
independently verified; ARM64 APK164591575bytes has SHA256
`05d8957d796ee68dd990c7e6d94ca2b64bfacce2e83a4d2a16467b436e04c534`.
Its native Android x86_64 evidence passed11input/20phone/23voice checks;
two explicit calls delivered37valid PCM packets. The32.95second movie retains
the actual engine mix. This accepted source is separate from this rural candidate.

All source continues on feature/orom-sarband and Draft PR2. Main is not merged.

## Product changes

The continuous fictional district spans1536×2048m. The old coast and Sarband
village remain at the original coordinates;2new villages occupy graded sites
at(-250,34,800) and(280,92,1530). The named valley/orchard/spring/pasture roads
cover2788.74m, with a surveyed maximum grade8.22%. Roads lead to physical homes,
services, orchards, a stream crossing, farm/pasture and a spring. The bridge
uses a separate sloped collision deck above a genuinely cut stream bed.

A shared arithmetic layout supplies terrain, tyre surfaces, maps, authority
bounds and routes.64m terrain cells are built on one worker, with mesh/resources
finalized in measured bounded stages. A coarse complete-world render-only
mesh fills the horizon; a768-byte mask removes overlap with detailed cells.
Physics and complex buildings remain bounded near observers. The few bridge
shapes are intentionally resident so a streamed approach cannot lose its deck.

Six new household pairs have stable IDs, homes, beds, relatives and jobs.
Their near representation uses real capsule movement and the existing furniture
and doorway navigation; distant records advance bounded routes and needs.
They eat from finite household pantries and work at real staffed counters.
A closed or unstaffed service does not dispense goods. The Companion phone
app shows actual carried bread and consumes a real item, and can request an
atomic world checkpoint. Maps include the whole district, named destinations,
actual roads, live vehicles and only consented friend locations.

A distinct original Dehqon pickup is added to the existing fleet. It has
separate body geometry, a crew cabin, ribbed cargo bed/downward tailgate,
4independent doors, hood, steering/suspension/lighting and5original sounds.
Finite cargo changes the mass and centre of mass, not just a label. A bounded
owner delivery uses real walking, boarding, tyre forces, braking and supported
exit. Driver reservations are separate from network peer seats.

## Persistence and network contract

World checkpoints use length+SHA256 integrity, an atomic rename and prior backup.
Variant decoding forbids Object construction. Whole records are validated before
changing the world. Restoration prefetches real terrain before placing a body,
resets stale local vehicle/input/camera state, preserves doors/cargo/access and
families, and safely waits for an active NPC driver to park and exit. A LAN guest
cannot overwrite their offline world; disconnect restores the private state.

LAN protocol9 supports4vehicle identities and the expanded coordinate bounds.
Host-owned rural state follows the union of peer observations. Door, service,
loan and conversation proposals are authenticated, rate-limited and checked
against actual reach, occupancy and collision/line-of-sight. Private inventory
and per-profile conversation memory are not broadcast world state.

## Measured local findings

- Old terrain anchors remain exact; north travel joins continuously.
- Stream collision/render triangulation differed by23.5cm during development;
  matching the heightmap diagonal reduced72native samples to13.4micrometres.
- Actual walk110.53m had a2.7cm maximum capsule/support gap and0.67mm legacy seam.
- Constructing a house originally tookup to112ms in this Linux environment.
  Baking48mesh resources before export reduced the same live building-stage
  peak to13.0ms. This is not a device benchmark.
- A loaded pickup travelled179.70m on the actual graded route, climbed7.62m,
  kept4tyres supported for all2471driving frames, and stayed within0.486m of
  the road centre in the pre-bridge fixture. The bridge revision is re-tested
  separately; old proof is not silently reused for changed geometry.
- Two complete process cold-save phases passed21checks after trip integration,
  including corrupt-latest recovery from a verified backup.
- Fullmain continuous travel passed10checks:1547.64m of force-based driving,
  a complete bridge crossing,4tyres supported for100%of driving frames,
  maximum0.0993m physics step/0.843m road-centre error, two village visits,
  peak154terrain cells/14collision cells and a supported on-foot exit.
  Only the initial starting pose was staged; no later car pose/velocity writes.
- Actual owner delivery passed14checks across two scheduled cycles (day/time
  explicitly staged, not a48-minute soak). The owner walked41.73m before
  boarding; trips197.80m/176.42m each used tyre forces, safe exit, real rear
  pickup and staffed counter handoff. Two crates40kg became8stock units.
  Interrupted moving-trip restoration produced one owner and no free goods.
- Rural population41checks include per-peer private relationship persistence;
  the host's own conversation history remains unchanged by a guest.
- Forests use three shared geometric tree LODs at25/75/190m. Existing coast
  tree geometry remains unchanged; distant rural trees retain actual branches
  and leaves while removing detail. Garden canopy clearance was corrected
  after a rendered bakery view exposed leaves penetrating the ceiling.
- Existing full fleet LAN test passed44host+46clientchecks with4cars and clean logs.

## Honest limits

This is a meaningful authored rural expansion, not a completed photorealistic
open-world studio production. Architecture and pickup are stylized original
assets. Human models and most animation reuse the documented licensed pipeline;
new natural Tajik speakers were not recorded. Existing speech remains121synthetic
clips from one Meta MMS base model under CC BY-NC4.0. Bed-edge rest is not lying
sleep. No general mixed traffic, bus/tractor driving, host migration, Opus/AEC,
encrypted LAN media sharing or native in-phone MP4 recording is claimed.

Galaxy A35 hardware, two physical Android phones, thermal/battery measurements
and production signing are unavailable in this environment. Software Vulkan,
Compatibility/llvmpipe and Android x86_64 results retain those labels. See the
execution ledger and source-bound CI evidence for the final accepted state.
