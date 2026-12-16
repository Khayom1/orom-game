# LR-048 | Роҳбалад passenger minibus

**A playable class for fleet integration, not a population or release claim.**
Four additive paths only. Base: `6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21`.
No shared factory, saves, placement, map, networking, signing or export settings
are changed. The extra Main vehicle below is a disposable QA placement and
does **not** count toward the world inventory.

## Reference and design decisions

- [Tajik Ministry of Transport](https://mintrans.tj/index.php/surface-transport-city-routes)
  distinguishes numbered passenger minibus routes. A
  [World Bank-hosted transport assessment, §14.2.4](https://documents1.worldbank.org/curated/en/099100925165513627/pdf/P181029-7250ec33-2281-4764-8788-3a28696f2105.pdf#page=372)
  describes numbered white vans in Dushanbe. [Regional reporting, 21 April 2026](https://www.weproject.media/articles/detail/varzobskoe-ushchele-vodopad-goryachie-istochniki-i-kupanie-v-30-minutakh-ot-dushanbe/?amp=y)
  describes minibus travel into the Varzob valley, including a connection
  to Khoja Obi Garm. These support a valley shuttle archetype, not the
  prevalence of a specific make, fleet share or a current timetable.
- [Manufacturer dimensions, p. 8](https://www.ford.co.uk/content/dam/guxeu/uk/documents/brochures/cars/BRO-transit_m2_bus_25.5MY.pdf#page=8)
  put one medium minibus at 5.531 m long, 2.059 m excluding mirrors,
  2.420–2.484 m high, with 3.30 m between axles. OROM's design is shorter:
  5.306 m shell length, about 2.08 m at the roof (2.227 across arch trim),
  about 2.44 m high on settled suspension and **2.90 m** axle spacing.
  No copied mesh, logo, photograph, or matching make specification. The
  geometric number 12 is fictional route dressing, not an advertised destination.
- [Godot 4.6 rigid body integration](https://docs.godotengine.org/en/4.6/classes/class_rigidbody3d.html)
  and [3D performance guidance](https://docs.godotengine.org/en/4.6/tutorials/performance/optimizing_3d_performance.html)
  inform the custom inertia, contact forces, batched opaque trim, separate
  glass and visibility limits. This uses the existing local geometry builder
  and sound bank only; no new downloads, textures or audio streams.

## Integration contract

Instantiate `res://game/passenger_minibus.gd` for kind `minibus`. Call
`configure_owned(data, height_function, climate_model)` before adding it.
Require a unique stable id and a real home and owner. Factory paint defaults
to warm white `#e4e7e3`; pass a Color to override it. The model supplies
`vehicle_kind=minibus`, `variant_name=Роҳбалад` and a Tajik map label.
Use the normal owner/loan path and board/exit/wildlife signals, not the
fixture's manual guest grant. Spawn at road height +0.68 m. Keep clearance
for ±1.30 m mirrors, local Z −2.51 to +2.80 m and the opening hood, front
doors, sliding side doors and rear hatch. Park away from navigation lanes
and gates, on a flat roadside turnout with room for passenger exit.

Six existing door channels in order FL, FR, RL, RR, hood, hatch. Four
claimable seats, 0 driver and 1–3 passengers, plus two visual-only rows.
No extra LAN seat or freight channel. Host obstruction checks stop each
rear slider; its replicated open fraction drives the same 0.166 m outward
and 1.041 m rearward travel on a replica. Opening any panel prevents launch.
No door teleport through obstructions. No kinematic speed clamp.

The 3,180 kg loaded coach uses a raised, rearward mass centre, distinct
principal inertias, the shared four wheel contact/spring solver and higher
rear static compression, gradual power take-up, reduced steering with
speed, and tractive taper toward 16.5 m/s forward or 4 m/s reverse.
Those are power limits, not absolute downhill speed promises. Opposite
pedal braking and tyre grip stay under the existing solver. The engine
uses different RPM/pitch and load gain on the existing loop; not a new
recording. Road and rain sound paths remain shared.

## Native gate

Use a disposable user directory with an imported checkout, Godot 4.6.3
official Linux, headless dummy audio; no actual network or saved world.

```sh
godot --headless --audio-driver Dummy --path . --resolution 1280x720 \
  --fixed-fps 30 --script res://qa/passenger_minibus_test.gd
```

An initial parse error in the cabin builder was corrected by annotating
the lateral coordinate. Re-run: **29/29**, exit 0, no reported script
errors or warnings. Log SHA-256 `e22bab5f6e08fffe5c3204328756064d97c7c02ed1e9be26c3969acc6b9d7131`.

- Near model including four wheel instances, cockpit and dials: 12,070
  triangles and 35 mesh surfaces (caps 20,000 and 42); not GPU draw counts.
  One shared rim mesh per van. Cabin cut at 38 m, steering at 22 m, wipers
  at 30 m, instrument detail at 8 m, shell and wheels at 105 m. Far settled
  sleep and near wake passed. Two headlights and three audio players.
- Closed flat comparison with fixture input: front/rear spring compression
  0.159/0.187 m vs stock SUV 0.150/0.133 m. Equal pedal for 160 physics
  ticks: 4.217 vs 7.222 m/s. Braked to 0.004 vs 0.007 m/s. Coach reverse
  −3.671 m/s. Door obstruction held at 55.47%, resumed after post removal;
  snapshot restored translation; held throttle with door open moved 0.91 mm.
- Offline Main: injected one test coach at (24, 12.5) XZ and staged the
  player near each door. Checked denied private access, then granted a loan
  in the fixture, acquired the real context target, dispatched enter, drove
  **4.39 m** with W, verified engine pitch, lights, moving wipers and refusal
  to exit in motion. Space braked to 0.015 m/s. Driver exited, rear-right
  slider opened fully, passenger occupied seat 3 without engine and exited.
  No unoccupied drive override in Main.

Still required separately: real world distribution and discoverability,
integrated owner permissions and persistence, end-to-end LAN, matched
render/audio inspection, full mobile performance and signed Android
provenance. Headless results do not certify those gates.
