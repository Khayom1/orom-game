# Solo vehicle entry: handle reach

Voluntary Solo entry now keeps the original camera heading and collision
body. The visible human turns toward the selected model-specific door
handle and lowers the hips using a bounded planted-leg solve before reaching
with the existing authored skin. The first-person hands copy the same
evaluated skeleton pose. Other door gestures, direct restore and LAN seat
ownership do not request this body turn.

At the actual animation contact event, the fleet samples the evaluated palm
attachment in world space. A finite separation of at most 0.25 metres from
the authored handle anchor is required before the completed gesture can
commit entry. This tolerance accounts for the original rig and coarse
handle anchor, not exact finger-to-handle contact. Movement, an obstructed
reach, or loss of the selected seat cancels as before. An out-of-reach
gesture offers a short prompt to step closer.

It is not a new physical opening door, full walk-through entry or animated
exit. The original seated socket and normal exit clearance remain unchanged.
The standalone real rig test checks the facing, contact distance and unchanged
body origin from either camera mode, including a deliberately distant target.

The source-profile rig regression also samples the left and right front
handle anchors computed by the eleven orderable model profiles at each
catalog's flat-ground outside-door offset, in both camera modes (44 cases).
For one-seat legacy models the second anchor is only an IK symmetry fixture;
this does not create a passenger seat. Uneven ground, body collision at each
vehicle and physical Android appearance remain separate verification.

Verification: 24/24 direct rig cases, 44/44 front-handle profile cases,
112/112 imported-skin/motion/IK checks and 24/24 stock world entry/drive
checks on Godot 4.8 headless. In the actual ordered Opel test the ordinary
approach sampled approximately 0.118 m at contact, the intentionally
distant press did not board, movement cancelled the pending action, and
normal driving/exit continued. No physical Android rendering claim.
