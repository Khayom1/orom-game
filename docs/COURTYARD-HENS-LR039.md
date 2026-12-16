# LR-039 / LR-044: Sarband courtyard hens

This is a small original flock in the existing Sarband home_02 courtyard,
not a new settlement, terrain, inventory object, animal mission or new
shared asset pack. Base e9421b6f6cc0d0ed65f31fcba5396abb15728cd9 (#30).
The exact home name, geometry, furniture, player/owner routes, phone,
terrain and previous animals are unchanged.

## Regional and behavior references

- [UNICEF Tajikistan 2023 survey, table 10](https://www.unicef.org/tajikistan/media/5856/file/IDD%20survey_ENG%202023.pdf#page=22)
  records household poultry keeping for own consumption. Local context,
  not an assertion that every household has a flock.
- [UNDP, poultry in Dara village](https://www.undp.org/tajikistan/stories/mahbubas-green-journey-dara-village-tajikistani-rural-woman-inspires-community-solar-powered-poultry-farm)
  is a contemporary rural example. It does not specify the invented
  Sarband flock's breed or housing.
- Bare earth exploration, scratching/pecking, short ground trips and
  perching are described in the [EFSA 2023 laying hen opinion](https://efsa.onlinelibrary.wiley.com/doi/10.2903/j.efsa.2023.7789)
  and [NZ animal welfare code](https://www.mpi.govt.nz/animals/animal-welfare/codes/all-animal-welfare-codes/code-of-welfare-layer-hens).
  The game's roost and response distances are presentation parameters,
  not animal welfare guidance.

All three silhouettes and their roost are built in code. No models,
trademarks, reference photos, voices or other downloaded assets ship
with the change. Warm, pale and charcoal feather colors are fictional
individual variation; no breed or geographically unique stock claimed.

## Placement and low cost

The existing mapped Sarband home_02 faces the public lane. The flock
occupies just the pocket inside the right garden, in house-local metres
x 4.75 to 6.05 and z -10.53 to -7.35. The front gate lane and porch
approach remain clear. Hens move on measured ground support and reject
an obstructed segment. A short pose transition puts them on the low
wooden roost at dusk. Awake hens peck, alternate short wandering routes
and retreat from the local player at close range. No collision bodies,
network state, save schema, new sounds, damage, pickup or harvest. Their
movement is local ambient presentation, not a claim of synchronized
positions over LAN. Actual last frame is not replayed across sessions.

At most three hen instances, one visual roost, 19 surfaces and 3,500
near triangles. The initial coast allocates no hen meshes. A single
quarter-second observer check wakes at 31 m on ready terrain, sleeps at
39 m, and suppresses flock simulation and mesh visibility when distant.
Each awake controller updates steering at 10 Hz; small pose changes use
the existing physics cadence. No always-awake rigid bodies or per-bird
processing nodes.

## Native gate

Use the approved native queue (or the local OROM runner) with Godot
4.6.3 and the verified licensed assets already prepared. In an isolated
checkout use the committed qa/courtyard_hens_test.gd script, 1280x720,
headless / Dummy audio / fixed 30 display-step simulation. The gate
checks dormant spawn, original animal inventory, input-based walking on
the real lane, camera projection and actual static rays, support and
visual budget, retreat, day/night roosting, near/far cycling, and matched
headless callback/timing observations with the flock enabled and disabled.
A headless timing comparison is a host observation, not GPU or Android
FPS evidence. Actual screenshots, physical Galaxy A35, APK, sound,
network multiplayer and broad world acceptance are outside this unit.

Checkpoint: source and gate implemented; cold native run pending.
