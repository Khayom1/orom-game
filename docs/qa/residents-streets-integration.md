# OROM living streets (development preview)

The inherited control is the signed Traffic 32 game, source commit
`90fef12bdbe8489c36a60e4556ea23e918a3c0e1`. Existing vehicle art, player
vehicle seats and source environments are not replaced by the civilian work.
The development scenario is Solo. Removing the old tap-to-speak button also
applies to Friends; it does not change phone or microphone networking.

The 300 facade addresses are game records, not real-world residents or verified
human use of mapped building shells. Most have no modeled interior. The resident
reaches the actual doorstep contact, goes behind a visible and physically solid
privacy panel, and transfers offscreen to the indoor schedule; there is no door
UI, false interior or crossing through a wall. Only locally interesting walkers
are materialized. The offline geometry audit checks all 300 route records;
the native continuous-motion tests are separate samples, not a traversal of
every address.

Named role activity is tied to its actual entrance/check-in, desk, ward,
classroom, counter or market stall; the legacy biography strings do not
automatically create jobs. NPC work articles appear for the corresponding work
and get put away. The two added private-car owners have distinct existing
resident IDs and local store trips; no paid item, personal player car or second
copy of the same person is introduced.

Movement uses the shipped animation rigs, matching stride rate to actual motion
and preserving animation progress when the detail model changes. Paved-road art
can rise above the terrain collider; render support for both shoes follows the
real visible surface without lifting the physical capsule. Native animations
and game fixtures are not a GTA-equivalence claim, physical Galaxy A35 test,
or full-device multiplayer performance report.

## Ordinary road visibility and service vehicles

Traffic 32 can select a Corolla for an NPC. The catalogue's seven loadable
models did not mean seven visible encounters: short admission ranges combined
with the near-camera protection could exclude cars coming straight towards
the player. Scheduled cars can now prepare ahead beyond the actual fade
envelope, while the main and active handset cameras still prevent an in-view
near birth. The single high-detail civilian-car slot prefers a visible car to
one behind the player, with turn hysteresis. This does not raise the corridor
body or high-detail quotas, and does not change player-owned vehicles.

The Panj clinic and market are separate services, not substitutes for two of
the civilian catalogue cars. Their light LOD bodies now have different cab
and cargo/rear details, lights and brakes, while the old axle and collision
envelopes remain. The large Sprinter is still restricted to its surveyed
corridor, not substituted into tight civic routes.

The ten named interurban taxis comprise two at each rank and typically three
occupied trips towards each end. They exchange at each rank, yield and wait
on the road, and depart according to demand; this does not mean six bumper
positions are moving at every instant. Only carless residents can board the
scheduled service, with four distinct passenger seats per driver.
