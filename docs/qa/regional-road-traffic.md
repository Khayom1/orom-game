# Yozgand – Panj: ordinary road traffic

Two independently scheduled directions traverse the existing, surveyed horizontal corridor; this does not create a road on uncertified land or change the 2 Opel / 2 Corolla owner fleet. The village lead is the existing mosque road, followed by the exact 7.2 km routed geometry and existing Panj terminal bypass, not a straight cut across fields. Direction-specific road-centre offsets select the right lane. Gate distances including different terminal branches are 7,343 m toward Panj, 7,439 m toward the village.

The accelerated *game* clock runs 16 village and 15 town departures per game day. These are designed commuter/courier trips, not a timetable observed in Tajikistan. Distant trips hold only numbers/positions, no mesh, driver or collider; near Solo cap 2 native cars / 1 detailed steering/seated human. Off-camera admission, far fade/collision deactivation hysteresis, and retained delay prevent a stopped car skipping its queue. Player camera and any live phone lens count for admission. Accelerating, wheel roll/steer, curve speed and swept stopping envelopes run on native roads. No weapon, missions, enforcement, or imported GTA content.

Headless Godot 4.6.3, stock title to Solo, correct original HD/far vehicle resource replay:
- `qa/yozgand_regional_route_audit.gd`: 8,604 native lane support probes and Corolla-size clearance in two directions. Zero misses/static obstructions. Maximum sampled surface offset 0.182 m. Budgeted road preparation over 86 physics frames, no one-frame bulk build.
- `qa/yozgand_regional_live_contact.gd`: visible lane refused spawning; after looking away a real dispatch reached road speed, yielded to a pedestrian at 3.42 m center gap and a parked private Corolla at 5.72 m, no displacement. Same body resumed twice and retained its delay on unload.
- `qa/yozgand_regional_passing.gd`: natural paired opposing dispatches, door-to-door and post-meeting progress; `--narrow` for a local rather than trunk road.
- `qa/yozgand_regional_driver_stress.gd --full-route`: the mounted private car is driven by stock steering, accelerator and brake, observes right-hand traffic, recorded at all native streaming seams. Does not teleport the car through encounters, turn traffic off, or change physics speed.

These are software/headless desktop engine tests, not measurements on Galaxy A35, an APK, or a comparison score for GTA.

## Negotiated two-player/three-player rooms

`room_road_traffic.gd` is an optional integration adapter, not a second local Solo traffic manager. A compatible host simulates; the guest renders only four-scalar records (ID, direction, measured route station, speed). At most two cars per view and one close rig; unseen distant authority may maintain up to four working chassis, not four always-loaded close visuals. A guest never creates an AI, collision body, seat, throttle, or an independently advancing timeline. Off-camera host activation and an invisible 185–228 m admission band around guest observers avoid roadside pop-in. Disconnect, old protocol or lost clock clear transient data. Individual room wire and carrier testing are separate.

Native two-controller replay: a guest over 3.5 km from the host saw the same moving trip, received a real full stop 3.11 m from the guest's fresh pedestrian position, then watched the same car continue. The distant host had no rendering rig for that hidden authority; nearby guest kept one. No change to four private vehicles. `qa/yozgand_regional_room_components.gd` passed 17/17 (component proof, not complete network acceptance).

Far guest physics uses host-only, non-rendering floor cells on a private query layer. The surfaces are copied from the four original indexed asphalt triangles per source-road edge, never new guessed splines or a guest collider. The original host camera, map stream, native collision mask and player floor are not changed. `qa/yozgand_remote_road_support.gd` 8/8: 102 samples on both lanes across 200 m; outside original streaming while host is 3.05 km away; exact source road heights (max 0.000 m error), 4 query-only pages, 0 visible nodes, all purged on departure.
