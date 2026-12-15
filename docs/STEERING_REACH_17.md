# Actual seated steering reach correction

This is a scoped foundation correction after accepted source16. It is not
combined cabin, driving-film, artistic or physical Android acceptance.

## Reproduced product defect

The final cabin observer on unmodified source16 arm animation passed22/23:
the large steering angle left the right/left wrists97.55/49.36mm from their
real wheel grips. The lead opened all six original cabin PNGs. Follow-up
measurement uses the actual imported player and resident skeletons, the
production SUV seat offset, the unmodified steering wheel centre/radius and
the original two wheel grip targets. Fourteen settled poses cover both rigs
at seven angles from−0.51 to+0.51radians. No target, seat, arm length or camera
was moved to make an assertion pass.

At+0.34radians, the original right arm needs686.15mm of reach, but its actual
upper and lower segments total556.86mm. Removing the existing10mm elbow
reserve cannot fix this geometry. The left arm is likewise unreachable.

## Product correction

The seated driver now brings the shoulder chain forward with the smallest
bounded spine rotation that places both unchanged wheel grips within reach.
The search has14coarse steps and3refinements, at most0.56radians, and blends
at2.4radians/second. The existing arm solver and imported limb lengths remain
unchanged. Unreachable targets still produce a measurable miss; they are not
silently clamped or stretched. Standing/released steering support decays away.

In the actual Rocketbox hierarchy the two thigh joints descend from Spine,
not Pelvis. Their evaluated global poses are counterposed after the torso
rotation, preserving the seated hips, feet and pelvis. The first-person
skin copies the same evaluated driving bones. Fishing and the two-handed
flour-bag pose explicitly opt out of steering support, including when seated.

## Actual native before/after

Official Godot4.6.3 executable SHA256
`f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3`.
Ordinary headless runtime, verified immutable imported inputs, no editor,
fixed-FPS simulation, asset substitution or physical-device claim.

Both source versions used exactly the same90-check observer SHA256
`f7d9eb5aac0bd5b24e46ed52332a588342fc17ee8008ceb620161d6cbde37885`.

| Observation | Original | Candidate |
| --- | ---: | ---: |
| Actual checks passed |76/90|90/90|
| Maximum measured wrist miss |137.545mm|0.174801mm|
| Maximum change in fixed pelvis/spine-pivot/foot positions |0|0.0002564mm|
| Maximum arm-segment length difference from unassisted reference |0|0.070662mm|
| Engine exit |1|0|
| Warnings/errors |0|0|
| Wall time |1.270703s|1.424014s|

The candidate uses at most0.515radians in these14poses. Original arm errors,
body points, both arms and every assertion are retained in
`docs/evidence/source17/steering-native.json`. The pose observer's contact
limit remains35mm; the length/pivot preservation limit remains0.1mm.
These short frozen-pose durations are not performance measurements.

An earlier diagnostic used44checks and exposed14actual reach failures.
An extended attempt then had a test-harness typed-array error in its dynamic
opt-out call; its result is rejected and retained. The harness was corrected
to pass an actual Array[Basis], and both original and candidate were rerun
against the same corrected observer. No assertion or limit was relaxed.

## Remaining acceptance

The original six-view cabin observer, retained character/phone/fishing/carry
gates, actual moving entry/turn/exit and first/third-person visual inspection
must run on the combined candidate. Small wrist error alone does not prove
natural shoulder movement, finger/palm contact, no forearm collision or good
seat clearance. The lead preserves these as explicit remaining checks.
The native90-check gate is now mandatory in the Android workflow/delivery;
source16 shipping remains unchanged until the combined build is accepted.
