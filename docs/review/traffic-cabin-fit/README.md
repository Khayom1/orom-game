# Actual traffic occupant cabin containment

The old household chair pose aimed the calves vertically down through
the floor: representative Opel ankle bones were only 24 mm above road,
Corolla 52 mm, VAZ 110 mm, Nexia -31 mm. The actual source cabin floor
triangles are approximately 230, 340, 305 and 225 mm above road.
The native matched old/new captures make the Opel and Nexia issue visible.
Both photos use the same actual shipped mesh, actual resident asset and
fixed camera; no body model or limb is removed.

Fit each existing non-dedicated traffic driver to the sampled cabin
footwell and steering anchors at the native near admission, without
new process callbacks, scaling, limb hiding, physics or network changes.
The two anonymous chair-capture rigs have thicker shoe/ankle extent
than the household rigs; their ankle-height offsets preserve the floor
band. Updated W202/Niva toe placement clears front bulkheads; VAZ right
shoe moves beside, not through, its actual centre tunnel. Move the IZH
toes behind its bulkhead; preserve the verified UAZ pose. School taxi
riders now also have folded shins contained in the actual Opel footwell
and hands near their own lap; unchanged four passenger slots, schedules,
role identities, shell, visibility policy and trip routing.

The exhaustive native tests used all 84 adult household profile identities
on each of seven active civilian vehicle meshes, all 14 actual anonymous
driver combinations, 32 actual taxi roster/passenger seat combinations
and two dedicated service drivers: 636 poses. Test used actual weighted
skin vertices and 25-mm XZ extremal bins for local underside and roof
triangle intersections, measured interior floor references, lateral
mesh extents and exact chassis-local attachment. 3,785/3,785 final checks
across the initial exhaustive suite with VAZ subset replaced by final
517/517 check run. The independent final 389/389 representative suite
used actual AnimatableBody3D roots and deterministic 67 m/s imposed
transform trajectory through 180° roll (attachment verification rather
than car handling benchmark). No collision solver/vehicle geometry was
changed. No claim of precise individual finger/rim contact, real phone
FPS or thermal performance.

Run native checks with Godot 4.6.3 and imported original character assets:
```sh
godot --headless --path . --script res://qa/traffic_cabin_pose_audit.gd
```
Optional SEAT_MODEL restricts to one body; SEAT_QUICK=1 runs the
representative trajectory test. SEAT_RESULT exports detailed JSON.
The native 1280x720, scale-1.0 matched renderer fixture is
qa/traffic_cabin_capture.gd; SEAT_CAPTURE is a destination directory,
SEAT_CAPTURE_REP=1 selects Opel and Nexia. Original captured PNG hashes
are in the receipt.
