# Ёзғанд: small-school courtyard

The existing paved line from gate to porch has a quiet weathered material. Two redundant rendered school-lot triangles overlapped the terrain at the same height and caused the alternating bright ground stripes. The guarded visual-only fix removes those matching top faces from the known mesh and its LODs, preserving the original binary and all 147 static shapes. It declines to edit unfamiliar mesh layouts.

Fixed stock before/after frames in clean view show the yard without the bands. Final A/B hold the camera exactly, preserve the 371 visible draw submissions, and remove two visible triangles. Stock walkthrough: 11/11 checks, 233/233 grounded ticks, same 21 support rays and position trace. This is a desktop Godot test, not a 90+ rating or a phone benchmark.

`godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_school_coplanar_walk.gd -- --expect-art`
