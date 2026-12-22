# Nearby voice: game-audio model

A LAN phone call is a different sound path. This module operates solely on
an opted-in nearby player's spatial speaker in the district's own World3D.

1. Measure **mouth to ear**, not camera distance. Hold the near level through
   1 m, then drop amplitude with inverse distance (10 m = 20 dB below 1 m).
   Taper out over the last 6 m before the game's 28 m conversation radius.
   The radius is a playability decision, not a physical constant.
2. Test the actual solids between players. A weighted bundle of three paths
   around the direct line changes progressively across a doorway. A full
   wall cuts both level and speech brightness; a thin closed pane is less
   absorptive than a solid wall. No ray hit means an open doorway stays clear.
3. Use authored interior floor volumes to distinguish listener/source sides of
   thresholds. Apply a small room reflection around an indoor listener, and
   modest boundary loss if the talker is outside, rather than placing a
   blanket low-pass on all indoor conversation. Pan at the talker's location.
4. Query the physics space at most six times per second per active pair;
   smoothly interpolate the gain, logarithmic cutoff and room wetness between
   samples. Farther than 28 m skips all raycasts. Only the remote voice bus is
   filtered; phone, footstep and world mixes are untouched.

This lightweight approximation does not compute wave diffraction, individual
room impulse responses or speech privacy. A wall can muffle a voice without
making it completely inaudible.
