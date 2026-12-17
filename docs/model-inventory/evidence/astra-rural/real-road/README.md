# Exact Astra G, actual Chashmasor paved road (headless engineering inspection)

Not a parking photograph or the earlier detached flat yard: the locked review
car and LR-127 rig were temporarily placed in actual streamed Main terrain. No
stock roster/ownership, save, controller, export, NPC or map was modified.
Using the 2007 trim-key test calibration is not OEM certification.

Eight checks: verified model lock, normal four-wheel ground contact, 240/240
clean driving samples, 6.384 m western movement on the visitor road, 3.114 m/s
peak, a stop on the actual surface, stable parking and no insertion into the
existing fleet. No native player boarding, LAN, long-route or handset result is
implied. The proof runs headless.

To reproduce, use a disposable clean checkout at this branch and perform the
standard OROM settlement asset bake. Extract `road-fixture.tar.gz` at the project
root (it adds only isolated test runtime, fixtures and the test script), validate
`sha256sum -c SHA256SUMS`, then copy this branch's `../viewer/models/*` files to
`qa/fixtures/fleet_road/astra/`. The exact viewer loader checks the Zstd payload
length and SHA before loading. Run:

```sh
godot --headless --editor --import --path .
godot --headless --fixed-fps 60 --path . \
  --script res://qa/tajik_astra_real_road_probe.gd -- /tmp/real-road.json
```

Delete the disposable checkout after testing. The archive is excluded from
game/Android exports; safety claims apply only to the fixture corridor. The
larger purchase/ownership/control integration remains separate.
