# Primary OROM district

The start menu offers settings, solo play, and local play with one friend.
Solo play opens at the original walking start in Ёзғанд.
Панҷ remains a continuous 7.198 km journey from the village. The
primary district offers two gray Opel Astra G cars. No old coastal world is
instantiated, paused in the background, or shipped in the district
Android resource package. The separate GitHub ref
`archive/orom-coast-before-yozgand-primary` preserves the full old scene,
Android export preset and dependencies. No old save is read, migrated
or deleted, and this district does not yet save the player's world
progress or simulate residents.

The physical pocket handset retains its authored 3D model, hand-pose
check, touchscreen apps, focus camera and real district-world camera
texture. The map app draws the same positions as the district route
mesh, not the old beach or a real-world location. Its media and
settings write into `user://yozgand-panj/phone`. Both phone viewports
are disabled when pocketed; the phone is initialized on first use.
There is no live LAN service or NPC calling in this version.

The Android preset includes only the district and the assets it uses,
plus the documented selected dynamically loaded models. Refresh with
`python3 tools/refresh_district_export.py` after adding dynamic content.
The headless script `qa/yozgand_primary_handset_test.gd` verifies the
normal launch, touch action, grip/focus, route map and lens lifecycle. Use `OROM_DISTRICT_PACK_ONLY=1` when running this
script from outside the checkout against the exported .pck to check
that old scenes and unused resident models are absent. The Android
resource pack is not an installable APK or a Galaxy A35 test.

## On-screen navigation

The circular north-up HUD map follows the current player's actual world
position and heading. It uses the authored village, the real road
vertices, and the transformed Panj street plan and supported civic
entrances, without importing the old coastline. Tap it to see both
settlements in the large map. Drag with one finger and pinch with two;
the touch midpoint anchors zoom. The top-right × restores the small map.
The lower-right locate control recenters only the map. Neither button
nor a gesture teleports or rotates the player, and walking/driving
input is blocked while the large map owns the screen.

`qa/yozgand_minimap_test.gd` and `qa/yozgand_hud_integration_test.gd`
exercise the stock startup, actual viewport touch/mouse events, map
coordinates, tap/cancel, panning, pinching, ×, and returning to gameplay.
No physical Android multitouch test is claimed.

## Gray Astra and instant seating

Two gray Opel Astra G Classic II (2007) cars are active, in separate
verified bays roughly 18 metres from spawn. They share the same models,
textures and audio resources. The other simpler car prototypes and alternate
paint examples remain in `archive/yozgand-24-car-fleet` and the original authoring fixtures; their art
and the old optional Sarband car do not ship in the primary Android
resource pack.

Walk up to any of the four real doors to see its own entry button.
Press once to claim the seat immediately without a boarding animation.
The avatar snaps to an idle seated pose (held without an animation loop
for parked passengers), and the normal exit still
requires a safe capsule-sized space. Only the front-left driver seat
has steering, pedals, reverse and driving controls. Passengers cannot
move the car, even if they try those keyboard or touch inputs.

The authored Astra medium/distant meshes are shared; no authoring mesh,
prototype yard, old players or old save is loaded.
Run `qa/yozgand_fleet_seats_test.gd` for door-by-door tests and
`qa/yozgand_district_fleet_test.gd` for real district collision,
boarding, moving and braking. Physical Android performance and APK
release have not been verified here.

## Phone grip

The local playable avatar now grips the lower right corner using its own
calibrated wrist angle and original finger bones, without resizing the
hands or the physical handset. The pose is evaluated in the same avatar
update as its handset targets. Focus does not substitute a second arm rig,
and the front camera can see the actual face even after an on-foot
first-person start. Pocketing clears the override and restores the previous
view; resident/legacy grip behavior remains separate.

`qa/yozgand_phone_grip_test.gd` checks the native primary entry point,
rotation without wrist lag, skin contact and case/display clearance,
front camera and pocket release. `qa/phone_hand_test.gd` retains the
weighted-skin test for the player and resident at different headings.

## Inland sound

The native player's grounded footsteps select distinct recordings for
paving, packed earth, gravel, grass, wood and rugs. Walking and heavier
contacts draw from separate banks where available, avoid immediate sample
repeats, and do not stack duplicate transients. Houses lower the outdoor
room tone and change walking sound; night reduces wind and stops daylight
sparrows. The system does not add fictitious crowds or trigger any bell
on footsteps. A district-only sound switch is available in the menu.

See the shipped [recording credits](../../assets/yozgand_sound/CREDITS.txt)
and [source/edit manifest](../../assets/yozgand_sound/sources.json).
The qa/yozgand_live_step_test.gd fixture drives the actual player,
observes audio routing through its real foot contact signal, and checks
muting and restoring the local mix in the default district.

The final rear-view pose lays the index, middle and ring fingers in
separate diagonal lanes rather than forcing all digits toward the back
glass. The thumb opposes the side edge and the little finger supports
the lower rim. The native regression measures lane order and separation,
proximal and distal bends, preserved phalanx lengths, back-pad gaps,
glass and lens clearance, and the retracted pocket state. The same
gameplay avatar is photographed at a matching camera angle for comparison.

## Astra vehicle sound

The in-district Astra reads its own engine RPM and wheel/driver telemetry
for recorded start, idle/mid/rev, rolling and brake sounds. Recorded
door sounds match successful board/exit interactions; the horn belongs
to the driver, not a passenger. The asphalt/earth mix follows authored
road/terrain, and the rubber skid layer requires actual grounded slip.
A parked car performs no per-frame audio mix work.

The collision effect is read-only: new native hull contacts select a
distinct metal, timber, masonry, or earth recording at the impact point,
with loudness based on impact strength. Tagged cedar benches and the
wire-fence upper panels retain their actual surface identity; untagged
mixed walls use masonry rather than an arbitrary metal clang. Weak
touches, repeated solver contacts and ordinary wheel support do not
retrigger impact sounds. No damage logic or car handling is changed.

See the shipped [recording credits](../../assets/yozgand_astra_audio/CREDITS.txt).
The engine and door source is a real recorded Opel Astra 1.6 16V, not
a claim to having captured the exact trim. Native Godot tests cover
driving and passenger audio authority and real varied-material impacts
in a separate fixture. No handset performance or speaker claim.

## Local two-player game

On the same Wi-Fi or hotspot, open «Бо дӯст бозӣ кардан». One player
creates a room; the other enters the displayed local IPv4 address
(UDP 27842). The host starts the district once the guest is connected.
No account, Internet relay or public server is used. Solo is unchanged
and needs no network. Wi-Fi client isolation must be off.

Host and guest use the same character model, with separate spawns and
independent movement. Both peers see one another move. Each has one assigned Astra; only the
owner simulates driving, while the other player sees its replicated
movement. Shared passenger seating and persistence are not provided.
Leaving the session returns the peer to the menu.

Run `qa/district_start_menu_test.gd` for touch and layout checks. Run
`qa/yozgand_lan_gameplay_peer.gd` in two native Godot processes with
separate profiles and the same evidence directory to test room creation,
join, walking, driving and disconnect. This does not substitute for a
playtest across two physical Android devices.

### In-game phone calls

In a connected two-player session, take out the phone and open
«Зангҳо» (Phone) or «Тамосҳо» (Contacts). Tap «Занг задан» next to
«Дӯсти бозӣ». The friend hears a ringtone and sees a prompt to take
out the phone. The pocketed HUD cannot accept a ring. The unlocked,
focused handset opens the incoming call page with Accept and Decline.
Declining stops the ringtone on both ends without enabling a microphone.
After acceptance both characters bring their phone up to the right ear,
and the control card provides microphone mute and hang-up without
switching to the handset camera. Hanging up lowers and pockets the phone.
The displayed «Таъхир», in
milliseconds, measures the round trip to the other game, not the time
for microphone audio to reach the listener. Solo play shows no contact.

Android asks for microphone permission when entering «Бо дӯст бозӣ кардан». Declining permission does
not require Internet or another account; no microphone samples are
sent without microphone access. Calls use the existing direct LAN
connection and do not record conversations. Use a trusted local network
and headphones if the physical speakers cause feedback.

For packaged regression testing, launch
`qa/yozgand_lan_phone_peer.gd` in two Godot processes with separate
profiles and a shared evidence directory. It exercises the handset,
accept/reject, measured RTT, audio on the receiving mixer, mute and
hangup. The headless microphone input is a test signal; physical
Android permissions and microphone/speaker acoustics require a
two-device playtest.

### Nearby conversation

Selecting «Бо дӯст бозӣ кардан» requests Android microphone permission
if it has not yet been granted. Declining still permits playing and
listening. There are no separate gameplay buttons for nearby voice.
Once granted, speech is available automatically while a connected friend
is in range and the app is in the foreground. Solo and lobbies do not
capture. While the phone rings, nearby voice pauses; once a call is
accepted it uses a separate microphone route. No extra permission prompt
opens during a call. When the call ends, nearby voice resumes.

Speech is positioned at the other character, noticeably weaker at
10 m than at 1 m, and fades out by 28 m. Actual collision geometry
muffles and darkens sound through walls, while a clear doorway lets
sound through. Crossing the indoor/outdoor boundary changes the sound
as the players move, and an indoor listener hears a slight room
reflection. See [the acoustic model](PROXIMITY-ACOUSTICS.md) for the
settings and limits. Nearby voice does not record audio and is intended
for a trusted local network.

`qa/district_proximity_acoustics_test.gd` checks the authored district
geometry and the stereo mix. `qa/yozgand_lan_proximity_peer.gd` checks
the in-game controls and audio travelling between two game processes.
These are not measurements from physical Android devices.

### Occasional Solo showers

Primary Solo sessions start dry. An occasional randomized light shower starts
automatically after 3.5–7.5 active minutes, with another randomly chosen 8–15 dry minutes
before another shower after the road dries. Each shower lasts 38–64 seconds,
then the paved surface dries over 85–135 seconds. The same authored asphalt
receivers cover the village arterial, inter-town road and Panj entrance, not
the inner Panj streets, curbs, crossings, or field/terrain materials.
A short non-shadowing drop batch is only visible during an outdoor shower.
There is no rain setting, added fog, screen overlay, rain audio, or change
to vehicle grip, hydrology, the lighting preview, or the archived coast.
The existing handset displays actual current conditions, not a forecast.
Local and online multiplayer weather remains unchanged.

### Android package scope

The database-free district remains independent of the archived coast.
The export preset leaves out the old deck/slate textures, legacy
vehicle sound loops, dialogue tables and authoring/road audit data;
those source files remain in the repository. Shared model code loads
coastal textures on demand when available to a coastal build. Panj
retains cedar, stone and its actual near and far civic models; current
car, ambience, footsteps and phone audio retain their files unchanged.

A Godot 4.6.3 Android PCK comparison showed 53,548,892 → 50,700,356
bytes (−2,848,536 bytes; 21 entries removed). These are game-data
measurements, not the complete APK size. The surviving 888 entries
are byte-identical; the shared model helper is the one changed entry.
Use `tools/compare_district_packs.py` to reproduce this comparison and
`qa/yozgand_trimmed_export_test.gd` to exercise the isolated PCK.

### Camera-aware detail

The road, terrain, horizon, nearby gameplay collision and positional
audio do not depend on the viewing direction. The renderer's ordinary
frustum culling remains enabled. Additional CPU-side rules govern
the **residency of expensive detail**, not whether a destination exists:

- Panj's six civic sites retain low-cost facades. High detail is
  requested before a padded view edge arrives, and released after a
  sustained look away. A nearby occupied entrance and the live phone
  lens are considered alongside the active gameplay camera.
- The route retains coarse canopy as a continuous fallback. Higher
  detail is prepared ahead and a bounded number of foliage batches
  can upgrade per frame, including when only the camera turns.
- The Opel bodies, seats and audio remain active as before. Their
  full cabin and wheels only instantiate when near and potentially
  visible (or being entered/driven); the lightweight model persists
  until the detailed one is ready. A short shared cache avoids
  decoding repeatedly on rapid left/right turns.

This is not an occlusion system that predicts whether every object is
behind a solid wall. Background audio, collisions, interactive physics
and previously invisible geographic detail must remain functional. No
Galaxy A35 frame-rate guarantee follows from the native test counts.
