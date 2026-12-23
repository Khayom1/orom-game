# Panj BMW M5 CS: Code33 integration

The Solo district gains one additional playable car in the already-authored
Panj visitor parking (the four marked P bays beside the shop). The four
original player cars and seven regional traffic models are untouched. The
existing Friends wire reserves only three owner IDs; its original four
physical cars remain unchanged. The BMW is deliberately Solo-only.

The genuinely detailed vehicle is the cinematic F90 mesh supplied by the
owner, not a generated substitute. The glTF's 314 bufferViews are byte
identical to the 19.36 MB GLB export. It contains 260,781 triangles,
14 texture images, four authored wheel assemblies, a full existing cabin,
restored laserlight optics, gold-bronze kidney surrounds, deep green PBR
paint, carbon, and TAJIKISTAN plates. Attribution and hashes are in
`assets/panj_bmw/BMW-M5-CS.manifest.json`. The car is adapted from
BMW M5 CS (F90) by fvrenbld, Sketchfab CC Attribution; badges use Wikimedia's
BMW mark. Source geometry is not claimed to be a measured factory CAD model.

The four visual wheels bind to existing native LR127 suspension hubs.
Centre alignment uses the actual exported wheelbase-centred model and
official track. The closed source body has no independent animated door
hinges; the existing instant boarding/exit system and its four actual
seat roles work without inventing door animations. Each seat marker was
calibrated against the supplied cabin's cushion surface. The BMW's
two headlights reuse stock paired beams and actual optic material slots.
Engine and contact audio reuse the game's existing sound bank, not a
recorded S63 engine. The authored body retains a single high-detail model;
native imported geometry LOD and frustum culling remain available.
The imported scene is requested asynchronously ahead of Panj arrival.
Placement uses native hull/ground collision checks; the unblocked marked
bay is selected once. Leaving the area never replaces the BMW by another
car or erases its present transform in the live Solo session.

Official specification:
https://www.press.bmwgroup.com/greece/article/attachment/T0324970EL/470779
and https://www.press.bmwgroup.com/asia/article/detail/T0325152EN/the-new-bmw-m5-cs

- 1825 kg DIN, 467 kW, 750 Nm, official 2.982 m wheelbase,
  1.625 / 1.594 m track, 305 km/h electronic limit.
- Actual eight ratios, reverse, final drive are loaded in the existing
  torque/suspension integration, not a velocity formula or a moving prop.
- Calibrated estimates: tyre radius (matched to source mesh), damping,
  clearance, CG, effective drag, grip, torque curve away from factory
  anchors, automatic shift timing, fixed equal AWD torque split.
  Neither acceleration nor braking is represented as a factory-measured
  result. The throttle governor eases demand near the published speed
  limit; no direct velocity write.

Tests:
```
godot --headless --fixed-fps 60 --path . --script res://qa/panj_bmw_drive.gd
godot --headless --fixed-fps 60 --path . --script res://qa/panj_bmw_parking.gd
```
These headless Godot 4.8 tests are not GPU, Android FPS, image quality,
or mobile memory evidence. The second test uses actual district menus,
Panj collision geometry, seat context, and the existing driving solver.
Release builds target Godot 4.6.3, with the original generated character,
audio and native network dependencies required for full game validation.

Observed on Godot 4.8: native fixture passed 16/16 (7 seconds of test
acceleration reached 152.49 km/h, shifted into fifth, then stopped without
stalling); actual stock Panj fixture passed 23/23 including all four real
door/seat prompts, passenger authority, hull clearance and native travel.
This checkout still lacked pre-existing native WebRTC, selected generated
character meshes and district sound pack; those warnings are outside the BMW
change. No Android release or on-device performance test is claimed.
