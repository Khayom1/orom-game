# Close handset hand: inspected local correction

The observed source-15 Mobile profile images expose a pointed thumb silhouette
and coarse palm/forearm surfaces near the Phone Focus camera. The screen is
clear and the hand is attached, but those contact properties do not establish
close-up art quality.

## What the source establishes

Read-only inspection of the shipped Rocketbox player GLB found 458 vertices
whose right-hand/finger weights exceed 0.8 and 760 triangles fully inside that
selection. Of those vertices, 102 have the palm bone as the dominant influence
and 70 have one of the three thumb bones as the dominant influence. The source
normal lengths are about 0.9987–1.0013; normals at coincident UV-seam vertices
agree within 0.028 degrees and those duplicate vertices have identical skin
weights. This is not evidence of missing smooth normals or split-weight cracks.

The current thumb contact at handset `(0.044, 0.010, -0.012)` produces an
approximately 110.6-degree bend between the two measured thumb segments. Moving
only the player's target down the same real side frame to
`(0.044, -0.018, -0.012)` is expected from the original bone lengths to reduce
that bend to about 90.1 degrees. It leaves the wrist, handset, camera, other
four fingertips, mesh vertices, skin weights, textures and normals unchanged.
Resident model targets retain their previous values.

This is a narrow pose candidate. It does not add hand detail or resolve the
remaining low-resolution silhouette and close-camera forearm limitations.
No normal-only replacement or new external asset is used.

## Actual local comparison

On15December2026 the official4.6.3 Mobile/Vulkan renderer produced all four
BEFORE and four AFTER views with the same scene and camera. Only the
character_visual source was restored to source15 for BEFORE; all other current
scene code was common. This is not an all-source15 versus final-source16
performance comparison. Both processes exited cleanly and every image was
opened and inspected. The high thumb peak visibly recedes in Home, Camera and
First Person, while the back-contact grip stays attached.

The measured middle-joint bend is90.20–90.44degrees after the correction.
The same459 evaluated weighted hand vertices remain free of screen/deep-case
intrusion in all four views. Maximum per-digit surface distance remains about
5.14mm. Original thumb segment lengths and wrist contact stay within their
unchanged bounds. The original low-detail palm/forearm silhouette and skin
texture are still visible; this is not acceptance of final close-up human art.

The cold BEFORE process took82.33s and warm AFTER14.93s. Those whole-process
durations include compilation/capture and are **not** an optimization/FPS
comparison. Raw logs, all eight images and their source/asset hashes were
retained in a persistent27-file local evidence packet, SHA256
`c8af8c126c734d64006318947308196791add89aae85a718dde66071dab8839e`.

## Final-source gates

`qa/phone_close_capture.gd` records actual Mobile Home, Camera, back-contact and
First Person views with source and original asset hashes. `--before` records
the unchanged runtime into separate `phone-close-before-*` outputs; the default
candidate run writes `phone-close-after-*`. It keeps every existing glass,
solid-case and five-digit surface-contact threshold, observes the actual thumb
bend and segment lengths, and exercises the ordinary pocket release.

The native `qa/phone_hand_test.gd` and `qa/held_pose_test.gd` must also remain
green, including movement, opening reversal, finite-stone interaction and the
unchanged resident rig. Both same-angle Mobile images must be inspected. A
candidate that introduces penetration or worsens the silhouette is rejected.

The local comparison is accepted only for the stated narrow pose correction.
The complete combined source still needs its new native/render/Android run.
Source15's earlier full-day observer was interrupted by executor replacement;
its partial observation is not a successful24-minute result. The recovered
ordinary-day job preserves its own raw snapshots independently of this capture.
