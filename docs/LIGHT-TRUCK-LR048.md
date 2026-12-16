# LR-048 | Корвон light cargo truck

An original, unbranded crew-cab truck. Base `6fab2c41fd92c2dfb62b8e462f5e6ff7fa7d2f21`.
Four additive files only. This class and its offline fixture are separate
from production placement. No change to existing helpers, missions, fleet
indices, save format, LAN limits, map, signed APK or releases.

## Why this vehicle

- The [2025 Tajikistan agricultural procurement notice, lots 1–2](https://tajikistan.un.org/en/298170-procurement-4-no-pickups-and-7-no-light-trucks-sue-variety-seeds-vegetable-crops-tajikistan)
  distinguishes pickups from light cargo trucks for regional seed distribution.
  It documents agricultural demand, not proof of delivery. A
  [Panjakent flatbed listing](https://somon.tj/tg/adv/17769115_porter-1-v-khoroshem-sostoianii/)
  and [district haulage offer dated 26 November 2026](https://ola.tj/listing/167477/gruzoperevozki-na-xundai-porter)
  corroborate the local type; they are neither market-share estimates nor
  game assets.
- [Manufacturer technical specifications](https://www.kia.com/ph/showroom/K2500/specification.html)
  give an example double-cab dropside at 2,156 kg curb, 3,360 kg gross
  and 2.415 m wheelbase. The OROM model is not a branded copy: 2,150 kg
  tare, a different 2.77 m axle spacing and a conservative 750 kg payload
  cap compatible with the existing game. Full 2,900 kg is **game mass**
  before any hypothetical passenger-weight model. No imported geometry,
  marks, advertising imagery or new recordings.
- [Godot 4.6 body-state API](https://docs.godotengine.org/en/4.6/classes/class_physicsdirectbodystate3d.html)
  for contact-point forces and [MultiMesh](https://docs.godotengine.org/en/4.6/classes/class_multimesh.html)
  for a fixed six-position payload pool. Use the existing game project;
  no network service, new library or external art pack.

## Class and integration

`res://game/light_truck.gd` extends the existing pickup for loan checks,
manifest validation, state transport, cabin instrumentation, wheel and
panel conventions, audio assets, distance sleep and observer wake. No
dependency on the new minibus. Select by `light_truck`, call
`configure_owned` with a stable id, owner and home before adding. Default
cab enamel `#365779`; galvanized bed and light contrasting drop sides.
Metadata includes `Корвон` and `Боркаш · Корвон`. Ground offset +0.66 m;
allow at least ±1.20 m for mirrors, −2.70/+2.62 m body envelope, separate
clearance for doors and lowering gate, and level ground. Front is −Z.
Six channels: driver, front passenger, left and right crew, hinged engine
service panel, bottom-hinged drop gate. Four seats with forward cab-relative
camera, hands and exit sites. No extra seat IDs. Set `cargo=true`.
Park by an agricultural collection point, not in a carriageway.

The physical model uses different axle positions and tire radius from the
pickup. Four spring contacts represent front singles and rear dual tires
(one patch per rear side, not six independently simulated tires). Progressive
rear helper springs, anti-roll, steering, longitudinal allocation, braking,
rolling and speed taper are truck-specific. The controller does not teleport
the body to brake. The existing spatial engine sample follows RPM and
payload-dependent pitch/gain. Fixed crates contribute mass, weighted centre
and principal moments, not freely sliding cargo. The code uses the existing
six-slot format, positive mass ≤250 kg per slot, ≤750 kg total. The rear
action requires a permitted nearby actor, gate down, host control and a
stopped vehicle. Trusted restore/snapshot remains separate. A new
player-facing freight menu, AI route or new mission is **not** claimed.

## Reproduction and evidence

Imported project, isolated HOME, Godot 4.6.3 official Linux, physics ticks
from the existing game settings:

```sh
godot --headless --audio-driver Dummy --path . --resolution 1280x720 \
  --fixed-fps 30 --script res://qa/light_truck_test.gd
```

**39/39**, exit 0. Raw log SHA-256
`b3970421b9c3ef9c5e168d25c2c17fa0781bb7f13be05a1c0a2565f024e7f5ba`.

- 10,570 near triangles plus 792 for six boxes, 38 surfaces including
  the cargo batch (caps 18,000 and 42). Three audio voices. Separate cab and
  platform, shared front and rear wheel meshes per truck. Cockpit cutoff
  35 m, cargo 56 m, shell and deck 108 m. Far parked sleep and wake passed.
  Mesh counts are not GPU timing or draw-call measurements.
- Closed fixture only: identical bench input for 163 physics ticks. Empty
  5.943 m/s, full 4.156 m/s, original empty pickup 6.244 m/s. Rear spring
  compression 0.074 m empty versus 0.130 m full. Loaded stop from 4.156 m/s
  in 1.277 m to 0.009 m/s, wet turn 0.383 rad, opposite-pedal stop and
  reverse −3.190 m/s. Rejected 751 kg, repeated slots and non-finite mass
  without changing accepted load. Local replica restored all six boxes.
- Offline Main QA placement at XZ (24,12.5). Player staged near panel:
  private denial, closed-gate denial, real context open and close,
  anonymous denial, permitted manifest load/unload/reload through game API,
  six active cargo shapes and disabled on unload. Actual driver context,
  no bench override, W drove 4.83 m loaded. Engine pitch, moving exit
  refusal, space brake to 0.005 m/s, lit lamps, safe cab exit and retained
  cargo passed. Loan granted by fixture; not a world loan-routing test.

Acceptance still requires ordinary integrated spawn and ownership path,
real save/reload and LAN peers, rendering and player audio checks, mobile
performance, signed APK and physical device evidence. This test-only spawn
does not increase the shipping population.
