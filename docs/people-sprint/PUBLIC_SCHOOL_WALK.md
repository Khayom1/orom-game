# Public approach, movement acceptance and reference

Source terrain: [native shoulder proof](https://github.com/Khayom1/orom-game/blob/8bd2b49cc1cb3784e8dfc52036b553039f2fe3fc/qa/settlement_routes/dehbaland_shoulder_evidence.json). It follows real mapped street alignments, but the two traversable shoulders and unsignalled crossing are OROM design; terrain support is native colliders, not a recent per-door survey. Route length is 596.04 m from school to the existing public shoulder close to the village marker, including the already verified 78 m. None of the six original game plots are used as destinations or destinations claimed for real people.

## Authored locomotion against the San Andreas target

Compare ordinary walkers against the **original** side of [Rockstar's official San Andreas comparison](https://www.rockstargames.com/videos/rr54344t), not the Definitive Edition. The [official mobile trailer](https://www.rockstargames.com/jp/videos/s57aa23r) is a separate mobile visual reference and not a handset benchmark. Those edited public shots are not a frame-parity result. No video, game files or textures are incorporated into OROM.

Break the acceptance into separate observations:
1. **Ground contact and speed.** OROM walkers are fixed native CharacterBodies, not visual position changes. Require stable stance on grade, flat road and verge; compare matched rear/side camera clips, keeping original speed and render scale. Judge visible foot-slip instead of assuming a collision capsule on the ground certifies planted shoe contact.
2. **Natural transitions and torso motion.** Observe the stand, turn, pavement entry and crossing-stop transitions. OROM already blends idle/walk and has a child-specific chair transfer. The existing walkway pose advances at 30/15 Hz based on near/far rig, and speed is calculated when a walk clip begins; this is not a real-time stride-length match during each acceleration or after scaling to different ages.
3. **Continuity and courtesy.** An existing named pupil must remain the same body, grounded through the local supports, wait at an occupied crossing, and leave it without stopping to speak. Predictive clearance and native contacts matter more than an invented '90' score. Don't claim original GTA SA has (or lacks) specific school routines from edited footage.
4. **Population and scope.** The game follows at most two watched pupils past the short existing route within the same seven-human budget. Nobody is newly created on a distant road. The next shot should check two silhouettes at rear and side camera plus clothing, body proportions and varied strides. School posture lighting, visible family resemblance and the lack of separately tuned foot placement remain quality gaps, not concealed by numerical ratings.

These checks do not cover the physical Galaxy A35, thermal throttling, Friends pupil motion or a whole-game GTA rating.


## In-game behavior and regression tests

After the existing short route, come on foot within 13 m and keep the pupil in view to allow them to continue. Staying near and watching advances an 18 m maximum chunk along the verified verge; turning away retires a follower only off-screen or at distance. If already on the road they finish that crossing first. Another pedestrian cannot speak to a pupil in the carriageway, and the new crossing's clearance waits on the same live traffic hulls used at РБ08. Existing room, seat, timetable, first crossing, and Panj enrollment logic are retained.

Run `qa/district_people/village_followed_stock.gd` on the stock native replay for the full continuation. Normal Solo title first. The observer follows from behind; the fixture does not assign an actor destination or move a child. It creates one fixed vehicle layer hull at the second crossing to verify a stopped car keeps the child out of the roadway; removal is test input, not a simulated real passer-by. Add `-- --leave` for the far/offscreen retirement check. This response is distinct from the already tested first crossing with a real regional commuter controller.

One new selected Android resource: `game/people/village_route_follower.gd`; the 594 existing rows remain. The real [native height record](https://github.com/Khayom1/orom-game/blob/d9d1068550dd79cfb7e315b98d304d7a2781d2c3/qa/settlement_routes/dehbaland_support_heights.json) is evidence only, not another asset.
