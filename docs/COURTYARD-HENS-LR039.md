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

Cold run on original checkpoint `3076962efdd07c339aebbfffba951d4d55603948`: **18/20**. Version and cold import passed; native QA exited 1, not a final pass. The two failed checks are retained below. The new probe waits a full unalarmed browse cycle, requires gait and bill dips across all three hens, and separately measures retreat onset, actual clearance and return to ordinary behavior. Production source is unchanged; follow-up pending.

Original output SHA-256 `5187eb89320b66e42a353426f411b3fc4d2eb2778b1e9fe7ed8f041d3d430d7c`, report SHA-256 `1ddc59fc7a0ee3a8d0ebbb7040319e256d3ca0286ada5ab9e0d21e9eb533eed3`.

~~~text
Godot Engine v4.6.3.stable.official.7d41c59c4 - https://godotengine.org

PASS Authored Main registers one dormant flock at beach 
PASS Existing two ducks, seven sparrows, four goat records 
PASS Existing route wakes exactly three hens 
PASS Near mobile geometry budget [2742, 19, true]
PASS No collider, player blocker, trigger or per-bird audio 
PASS Garden ground, no porch/road overlap [(16.39399, 6.506, 126.7862), (5.217632, 0.006, -9.600755), 6.39398956298828]
PASS Garden ground, no porch/road overlap [(17.10988, 6.506, 126.4378), (5.559721, 0.006, -8.884119), 7.10988426208496]
PASS Garden ground, no porch/road overlap [(17.95, 6.506, 126.84), (5.16, 0.006, -8.05), 7.95000076293945]
PASS Ordinary movement from the public lane towards the home [(10.25, 6.500625, 126.85), (14.0672, 6.500625, 126.85)]
PASS Ordinary camera has unobstructed garden hen sightlines [3, (14.24498, 8.050625, 126.85)]
FAIL Alternate real walk and peck poses 
FAIL Ordinary proximity drives retreat [19, 0.80386412143707]
PASS Dusk perch reached, no floating or teleport-only test 3
PASS Dawn activity leaves the roost 
PASS Matched headless callback bound, active false { "active": false, "steps": 0, "count": 100, "median_usec": 18591, "p95_usec": 37193 }
PASS Matched headless callback bound, active true { "active": true, "steps": 17, "count": 100, "median_usec": 18462, "p95_usec": 32001 }
PASS Matched headless callback bound, active true { "active": true, "steps": 17, "count": 100, "median_usec": 17561, "p95_usec": 38871 }
PASS Matched headless callback bound, active false { "active": false, "steps": 0, "count": 100, "median_usec": 14392, "p95_usec": 23622 }
PASS Distant release suspends simulation and hides mesh 
PASS Returning wakes same bounded three nodes 
COURTYARD_HENS 18/20
~~~
