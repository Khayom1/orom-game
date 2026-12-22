# Ёзғанд → Панҷ: optional Sarband 4×4 visit

**Settings → «Ёзғанд → Панҷ бо мошин».** The existing pedestrian visit is unchanged. This option starts a copy of the stock Sarband in the visitor's own world. It uses familiar driving and camera controls, actual headlights, a stopped-only dismount and reboarding. The parked vehicle remains available during the visit. Returning does not change the main player, other vehicles, world clock or save. LAN and the main-world phone benchmark are not supported in this visit.

Eight overlapping exterior-only game shells were fitted to the existing road throat. This aligns two inconsistent open datasets for play, not a correction to a survey. The source footprints, family interiors, public facilities and road geometry were not changed.

## Reproduce

Use a populated OROM checkout, Godot 4.6.3 and a disposable XDG data directory. Run the control/lifecycle test, then the same test with `-- --full` for the actual physics trip.

```sh
export XDG_DATA_HOME="$(mktemp -d)"
godot --headless --path . --fixed-fps 10 --script res://qa/visit_vehicle_native.gd
godot --headless --path . --fixed-fps 10 --script res://qa/visit_vehicle_native.gd -- --full
```

Frozen combined art and cancellable Panj staging: **30/30** control/lifecycle checks; **20/20** full-route checks. The stock car advanced 7,188.92 m in 54,410 actual physics ticks, within 3.97 m of the endpoint; all four wheels remained supported. No test transforms moved the vehicle. The latest material-only art refresh has a separate short runtime verification; no Android handset, APK or visual acceptance rating is implied.
