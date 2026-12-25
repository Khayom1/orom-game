# Regional taxi player boarding — source and native QA
Base review: 128f849825e2cdaaaeb12afb9be6f61e64891bb2
(tree 88b5cdc7e923093c1dbe2b8f88736d4d3a794fed). This patch is scoped
to Solo passenger interactions; it is not a signed build or an APK.

## Defect and correction
The previous passenger controller considered only the legacy local Panj
and western shared taxi loops. It never discovered the ten
SchoolMarketTaxis in the live regional service. The existing contextual
door icon now selects a physically stopped regional taxi, a reachable
specific passenger door and an unoccupied slot (front-right, rear-left,
rear-middle or rear-right). The HUD touch token binds body, slot and
door side until finger-up; a changed/released/invalid target does not
commit. A 950ms bounded touch lease prevents departure during an
ordinary active tap without allowing indefinite hold.

The genuine Astra and original complete player rig are used, with the
same chassis-local socket and real lower-limb/lap fit. No hidden limbs,
scale changes, new UI, player driving rights or private vehicle
ownership changes. The regional service owns departure, drive and
arrival. The player reserves exactly one of four passenger slots
(`player_taxi_seat` and `local_transit_passenger` metadata), which must
be honoured by the independently reviewed service scheduler.
At the next actual rank, the mapped kerb side is checked using native
floor, capsule, and access rays. A blocked curb keeps the player
seated and the arrival lease held; an ordinary exit tap cannot eject
the rider. Retry work is bounded; no new persistent UI.

LAN private passenger claims and replication remain unchanged. Shared
room service cars are host snapshots but have no authoritative
player-taxi seat RPC/claim; this patch intentionally does not expose
uncoordinated LAN taxi boarding. No physical phone FPS or APK claim.

## Reproduction and QA
Godot 4.6.3 stable, original pinned hydrated rig and authored near
Astra. Disposable test saves. The stock title regression can be run
with or without `--panj`; the native route fixture builds the exact
school/Panj route and uses the existing service, actual traffic car,
player, touch HUD and collision strips along the authored path.
A fixture omits unrelated world objects/traffic, so it is evidence
of route/state mechanics rather than a replacement for stock scene QA.

- Qualified HUD context touch: 78/78, including stale body/slot/door,
  cancel, drag, multi-finger, and invalid tokens.
- Weighted native cabin geometry: 30/30, five passenger configurations
  (four real regional slots and legacy front); 4,576 weighted original
  vertices per pose, zero missing shell samples/underside or roof
  protrusions. Minimum measured exterior underbody clearance 145mm,
  roof 27mm, shoe reference floor 50.6mm.
- Stock Solo Yozgand: 20/20, actual title/rank, ordinary touch, camera,
  safe exit and reboard; service naturally drove 8.076m with same taxi,
  zero measured seat drift, moving exit denied. This earlier run logged
  a teardown warning caused by the actor leaving the tree; the guard
  was corrected afterwards.
- Native bounded fixture: 14/14 with clean logs, actual dispatch and
  reserve, 24.044m departure + 37.997m actual Panj final approach,
  obstruction/arrival hold/clear curb dismount, and zero seat drift.
  Explicit staged middle ~6.452km, no full-map claim.
- Native continuous fixture: 14/14 clean, same exact 6.514km traversed
  without skipping on the native surveyed-path collision strip:
  24.044m departure + 6,489.556m subsequent motion, zero attachment
  drift, actual destination reservation and blocked/clear curb exit.
- Stock Solo Panj, initial failing run: 17/18; dispatch became
  inbound but physically travelled 0m. Native diagnostics at unit2
  bay0 showed full road support but two real layer-4 residents,
  p011_n01 and bog_family_02_n01, intersecting the actual front hull
  through +4m; +6m clear. The player capsule was not the obstruction.
- The service lane corrected pedestrian route/queue clearance without
  disabling physical collision. Candidate2 passed actual Panj 20/20
  with 8.101m departure, but independent static audit found other
  sidewalk furniture intersections, so it was not released.
- Exact final scheduler candidate SHA256
  bc03f962e7da76a6b8cf80902c62deef9d2ce7ae25310c218925294f2cd89d0a
  passed real stock Solo Panj 20/20: same unit2 carried player
  12.0094166874m inbound, zero measured seat drift, moving exit
  refused, listener in passenger mode. Both former blockers were
  still present, live physical layer4, taxi-relative
  (-7.387,-.030,6.973) and (-8.092,-.029,5.377), far behind/outside
  the vehicle. No error/warning in that run. Independent service
  release gates 12/12, startup 3/3, static native capsule route
  4458/4458 passed.
- Final fully integrated stock Panj (same exact scheduler plus
  approved school minibus and startup source, original player/HUD,
  all selected resources): **21/21 clean native checks**. The extra
  gate verified the separate real `SchoolMinibusService` was mounted
  in the same stock scene; actual taxi again drove **12.0094166874m**
  inbound with zero seat drift, same real vehicle, no driving authority
  or duplicate seat. Both former blocking residents remained live
  physical layer4 at the same safe outside positions above.
  Wrapper in the durable native proof extended the unchanged
  `qa/regional_player_taxi_touch.gd` to assert that minibus node existed
  after the actual title and world mounted. No fabricated passenger
  or collision suppression; no APK or physical phone claim.

Tests: `qa/qualified_context_touch.gd`,
`qa/regional_player_taxi_pose.gd`, `qa/regional_player_taxi_touch.gd`,
`qa/regional_player_taxi_arrival.gd` (optional `--continuous`).
The matching scheduler is required, not included in this patch.
Final Android source export selection retains the 781 original entries
in their exact previous order and appends only four real runtime scripts
(`school_minibus_cabin.gd`, `school_minibus_rider.gd`,
`school_minibus_service.gd`, `traffic_cabin_fit.gd`) for 785 entries.
The existing manifest generator `--check` and native ResourceLoader pass:
619 graph resources, 263 edges, 150 automatic native dependencies,
0 missing explicit/native resources, 20/20 required native asset/script
loads. All 935 source bytes matched exact base/intentional runtime or
previously verified hydrated originals. Only export_files changed;
package, signer, version and image quality settings remained unchanged.
No APK was built.
