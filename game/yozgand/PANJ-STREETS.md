# Panj arrival street finish
Panj's first 25 game metres now transition from the last Chapaev approach road into both existing Chashmasor art bypasses. This does not add or relocate a real street or alter the approved 7.2015 km source route, final station, elevation, reused civic layout, or gameplay collision. The signs, crossing and verge finish are authored game art, not surveyed copies of real Panj curb markings.

The terminal paving uses the same world-scale aggregate, binder and repair colors as the rural asphalt before branching left/right into its existing civic positions. The formerly flat ground under the reused pavements shares the packed road texture as compacted earth and mixed silt. A crosswalk at local Panj z=-8.9m is deliberately placed on the reused court's central promenade link. It consists of two sections, one on each branch, with separate yellow tactile landings. The visual-only low curbs stop at those landings and stay outside the driving path. A mottled hand-off between 19 and 25m keeps the rest of the reused civic road material intact. No access to school, clinic, police, pharmacy, grocery or bazaar was moved.

Texture change: **0 source bytes**, one existing 256px packed atlas. First street overlay replaces one previous draw with the same mesh/draw count and six extra triangles. Remains an isolated-visit feature. No edits to shared town shader or road shader; no physical handset benchmark or GTA-V quality grade.

Validation in Godot 4.6.3:
- Existing rotated destination integration: **61/61** with all six buildings.
- Dedicated terminal fixture with actual road and Panj assets: **67/67** wheel-lane/crosswalk support and capsule clear checks. Stock player walked each side from the approaching road without repositioning after spawn: both routes 4/4 checkpoints, 587 physics ticks total, zero trips off the floor or wall impacts. This is not a full Android or traffic simulation.
- Capture harness holds stock route and civic art fixed and changes only Panj pavement. It repositions a QA camera to the forecourt, without stock UI. It does not represent a screenshot from a physical phone.
