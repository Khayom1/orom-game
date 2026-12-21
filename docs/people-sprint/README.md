# Population pass: Panj and Yozgand (game fiction)

Baseline 64e4647f099a35ce713fccad3aee478182dfcec5. This work concerns inhabited streets, classrooms, households and reception areas, not real addresses or census observations. No additional HUD button or mission.

- The source index is the 40-family, 159-person OROM roster at Git blob 7927b94e5f5e3a55b0f99c9aedcdb1e4e128b0c0, and the existing committed address and school assignment. Identity, name and age survive localization. The separately identified public reception attendant is fictional district staff, not an invented occupant in a family. Farhod already has an existing canonical actor and is excluded here.
- The Panj one-room school actually has twelve double desks. Classroom seat centers are derived from the chair seat geometry in the shipped near mesh, not eyeballed points. The two cohorts are 24 in the morning and 24 in the afternoon. The remaining 21 schoolchildren retain their proposed Debland school; no unbuilt campus is silently moved to Panj. Preschool children are not spawned as unattended street walkers. A timetable entry alone is not an on-screen character.
- The six original OROM family models are from branch jarvis3/npc-40-families-mobile, commit bbaa9aefd02f1d68080d73a7483f38a6a4e35458, archives in prototypes/jarvis3-npc-40/family-F01/archives. Four exact models represent #121; two represent #122. Other identities share age-appropriate art/wardrobe variants; these are **not 159 bespoke faces**. Original asset lineage notices are under lineage/. Two native seated study poses for each child/adolescent art archetype are CPU-baked using authored bone lengths. Nearby/offscreen physical NPCs are streamed, classroom pupils are instanced; device performance must be measured on hardware.
- Native scene files use Godot 4.6.3 and tightly bundled Basis Universal textures. Visual art and camera/renderer tests are separate from timings. No Rockstar geometry, textures, audio, game binaries or recordings are reused.
- Tajik civilian lines are the project's writing, rendered privately with its previously pinned non-commercial Meta MMS-TTS-TGK voice; two readings per context. The speech is synthetic; it is not an actor recording. See THIRD_PARTY_NOTICES.md (“Tajik speech · non-commercial edition”). This edition's speech requires replacement or appropriate permission for commercial distribution. No model weights, microphone or speech service downloads are needed by players.

## Continuous shifts and detailed school interiors

Panj's 24 physical chairs belong to each cohort by canonical identity. While the player watches, a single pupil at a time leaves the chair through an actual aisle and the narrow door, crosses the yard, and later returns. The other chairs remain occupied until the path and body are ready. The six-person outdoor recess rotates each period; 18 others continue quiet reading or conversation inside. Distant/non-observed shift transitions resolve from the saved clock. The current campus and budget do not simulate all 48 moving between their homes and Panj.

Up to two pupils within about four metres use a full articulated handwritten-work/listening rig, not an extra set of seat occupants. The others share baked articulated meshes. Clothing dyes and restrained pattern/fibre variations keep original fabric textures, normals, roughness, AO and the identity's face/eyes; no unverified promise of bespoke faces. Social workers have original authored one-surface work props. The physical district handles the actual single teacher per Panj lesson shift, teacher handover at the gate, weekday-style appointments, unit intake and overnight medical rounds; these are fictional game schedules, not surveyed opening hours. There is no autonomous Debland simulation.

A counter, shop ledger or drop box has priority over a nearby pedestrian's hand icon. A conversation uses the canonical name and the existing contextual hand. Finger-down, swipe-out, cancelled press or swapping one person for another under the same caption cannot start speech. There are 30 original synthetic lines across 15 contexts; a customer or visitor is not given the staff member's answer.

Native tests: `qa/district_people/solo.gd` (grounded teacher, timetable, school, named clinic dialogue), `passage.gd` (real school door and return), `census.gd` (20 homes and 14 distinct place/time observations), `wardrobe.gd` (original material properties and variety), `touch.gd` (qualification), `lod_lifecycle.gd` (renderer-safe rig replacement). `qa/district_people/classroom_visual.gd` is a controlled visual fixture, whereas `capture.gd` captures the stock Solo game. None of these is a physical Galaxy A35 measurement.

For art direction only, compare against Rockstar Games' [San Andreas](https://www.rockstargames.com/games/sanandreas) and [official original/Definitive comparison film](https://www.youtube.com/watch?v=H4rYVsJ4v9Y). Use the original side for the requested target. A school concept has no direct scene-for-scene quality score: inspect locomotion, different bodies at conversational distance, animation transitions, crowd density, text/texture clarity, frame times and real-device stability separately. No Rockstar content is included in OROM.

The village workday uses only already accepted fruit-tree/vine coordinates held by the real scene; if a plant or supporting floor is missing, its worker is not staged there. It respects the prior 40-house identity/routine register. An afternoon public-forecourt/familiar-neighbor visit is authored game behavior, not attribution of religion or ownership to anyone outside OROM.

Nearby speakers now articulate their own original weighted jaw from the shipped Tajik sound's RMS envelope (18 samples/s, packed as 4-bit text; all 32 clips together ~2.6 KB). Pausing/interruption restores the neutral jaw. This is syllable timing, not microphone-driven speech, full phoneme lip reading, or new face scans. The 6 authored identities keep their exact facial proportions; others receive conservative, stable shape ratios on the articulated head (jaw, hair, eyes stay attached).

## Shared village campus

Subsequent native integration connects the 21 formerly register-only pupils to the existing two-room rural school, distinct from Panj's 48. Younger children use 11 of room A's 12 real chairs; older children use 10 of room B's 12. The two village teachers have the same roster identities already assigned there, one at each physical teaching station. This is a fictional local game catchment and 08:00–12:00 timetable, not a real school census or new replica of a specific school in Деҳбаланд. Asset markers and collision geometry come from OROM's existing small school. The placement gate is `qa/district_people/village_campus.gd`; physical station/road tests belong to the geography lane. Walking entrance/dismissal is assessed separately from desk occupancy. No new house, student or network replication packet is implied.

### Watched village arrivals and dismissal

In Solo, the 21 village pupils now use the existing gate apron, entrance ramp,
corridor and classroom doors. Their chair-side transfer faces the measured desk;
the seated representation relinquishes the identity before the walking version is
displayed. At dismissal they continue through the entry and out to the public
verge. The two Panj cohorts remain separate. A player arriving halfway through
the day sees the elapsed timetable; a player who stays sees the queue physically
advance. No pupil is moved past an obstruction to keep the clock on time.

Run `qa/district_people/village_pupil_paths.gd` for a compact native
collision/animation fixture (real campus and pupil rigs, flat external
verge); `village_pupil_stock.gd` exercises the actual Solo menu, world, school,
roster and streaming director. `friends_classroom.gd` separately checks two
passive observers on a synchronized clock; it is **not** a transport test or a
claim that walking children are already replicated. The simulation is local to
the school; it doesn't depict every pupil's journey from their house. These
checks measure behavior, not a visual-parity score or FPS on a phone.

After leaving the school, pupils share the measured 78 m road approach toward
Деҳбаланд instead of choosing the road direction by seat number. It follows
the school-side verge of 377212635, waits before the РБ08 crossing, and continues
on the verge of 666756977. These are OROM walking positions, not an assertion
that the real road has a marked crosswalk. [Survey and native capsule proof](https://github.com/Khayom1/orom-game/blob/45d479267c58e22727b349745359baf05c8050fe/qa/settlement_routes/school_shoulder_evidence.json).
The native traffic fixture `qa/district_people/village_curb_traffic.gd` uses a
layer-16 moving vehicle body; during a blocked or closing gap a pupil stays on
the near verge instead of stepping in front of it.

The live pedestrian budget remains seven **total district walkers**, including
the teachers, not seven per classroom. Pupil gait and chair transfers use the
existing character rigs. At most two of the school walkers can upgrade to their
original near mesh; the same district update cannot swap multiple walker rigs.
If a returning pupil stays with the observer outside the school radius, the
public-side trip can finish without loading a fresh classroom behind them.
