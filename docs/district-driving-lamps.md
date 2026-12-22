# Paired road lamps and pedal-driven stops

Applies to both of the district’s actual vehicle families (two Astras, two Corollas).
Same driving HUD: tap the lamp to cycle off → dipped → main beam → off. No
automatic “at rest” stop lamp. The existing service pedal (including actual
service-brake interlocks / menu / phone hold) brightens the two rear lenses;
release returns them to dim tails with headlights on, or stock lenses with
lights off. Selecting reverse or using only the separate rear handbrake is
not the same as applying the service pedal. Driver exit extinguishes lamps.

Dipped uses two independent unshadowed 32 m cones angled down 5°. Main uses
the same pair with a narrower, flatter 76 m cone; there is no extra pair,
shadow map, or extra dynamic rear light. Parked unlit cars allocate no spots.
The light positions follow the body and both asset tiers. The existing optical
mesh surfaces are overridden per car, not the shared original material;
both reflectors flare, rather than the entire transparent cover. The main
beam adds illumination at the inboard chambers. No change to art pack size.
Peer traffic uses the previous on/off flag: lights-on is drawn with two dipped
beams at the peer. High vs low and the service-brake lamps are not transmitted
by the old protocol. No network protocol or vehicle authority change here.

**QA:** code30 source base e124ed02; original APK resource overlay + Godot
4.6.3 native, Android-safe preset, unmodified title and parked cars. Run
`qa/yozgand_paired_road_lamps.gd` (156/156): original Solo entry, actual
touch driver door, lamps and brake/release including with front lights off;
both sides’ authored front/rear vertices, isolated same-family parked
vehicle, actual light-cone coverage 9 m vs 52 m, and both LODs.
`qa/yozgand_district_fleet_test.gd` (138/138): four cars/door access,
wheel torque and travel, actual braking, shared meshes, no passenger switching.
Separate geometry occlusion sampling of the shipped front and rear mesh
confirmed an unobstructed lit area on each side, on both vehicle families
and detail levels. On the decimated Corolla front, the opaque simplified
housing used to expose only 1 dipped-beam grid sample per side. Masking the
original low/high apertures directly on that existing surface (no new draw)
exposes 21/22 left/right dipped or 29/30 left/right main-beam samples,
without lighting the bumper or grille. These are native headless/geometry checks, not pixel
photometry or FPS/temperature readings from a physical Galaxy.
