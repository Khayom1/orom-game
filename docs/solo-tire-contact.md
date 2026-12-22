# District vehicle contact response (Solo)

The stock Yozgand–Panj fleet previously selected dry asphalt even when the road
noise and footsteps reported an unsurfaced street. The native chassis already
had calibrated tire friction and rolling resistance; this change feeds it the
material beneath **each of its four existing suspension rays**. Road edges can
now put opposite sides on different surfaces. Paving, gravel, packed earth and
grass are distinct. The optional authored damp-earth material selects the moist
packed-earth calibration, not deep mud or global rain. These are gameplay
coefficients, not certified tire or road-safety measurements.

* Native, explicit collider tags take priority. Ordinary district terrain uses
  the authored local-road widths/shoulders, the corridor, Panj roads, and field
  polygons. Village road segments use fixed 32 m bins and preserve tie order.
* No extra physics raycasts, per-frame world scan, or per-visited-tile cache.
  Each tire remembers one support and contact point. First/new support queries
  immediately. On continuous support the four wheels take turns at 60 Hz;
  resampling requires more than 20 cm of displacement from the last lookup.
  Parked/frozen cars do no simulation. A tire in the air applies no ground
  force. The district sound mute switch does not gate material lookup.
* Only the stock Solo fleet opts in. Existing LAN/seat/remote proxy authority,
  vehicle health, gearboxes and brake/idle logic are unchanged. The world
  does not synthesize rain or damage from these contact labels.

## Reproduce on a prepared/imported project

    godot --headless --path . --fixed-fps 60 -s qa/yozgand_tire_contact_test.gd
    godot --headless --path . --fixed-fps 60 -s qa/yozgand_tire_contact_test.gd -- stock
    godot --headless --path . --fixed-fps 60 -s qa/yozgand_district_fleet_test.gd
    godot --headless --path . --fixed-fps 60 -s qa/yozgand_brake_wheel_lock_test.gd

In Godot 4.6.3 Linux headless, the controlled equal-speed (12 m/s) Opel
brake run stopped in 7.57 m on paved support versus 12.92 m on grass.
Without braking, speeds after 200 ticks were 11.46 and 10.51 m/s respectively.
Split braking produced 0.079 rad of yaw versus symmetric straight-ahead grip.
These are native solver results on a controlled flat surface.

The separate stock-title run boarded an actual Opel, drove and stopped on its
packed-earth bay without stalling, and parked/exited. A stock-map probe with
all four suspension rays on an authored Yozgand road edge reported paving on
the two left wheels, gravel on the two right wheels. Samples also checked
the corridor, Panj, fields and village streets. This is not an Android FPS
benchmark, a multiplayer playtest, or an exported APK.
