# A school day in the shared village campus

![One younger classroom in the shipped Solo world, seen from the player camera](rural-lesson.webp)

This is the existing village building just off РБ08, not school No. 34 in Panj. The two rooms have 24 physical seats. In this game timetable, 11 residents aged 7–11 study in room A and 10 aged 12–17 in room B. Their 21 source identities belong to the existing 159-resident roster. Separate town cohorts (24 in each shift) are unchanged. This is a fictional catchment, not a claim about actual school enrollment or real homes.

The school sits at local district X/Z (−183.55, 347.56). In Solo a pupil uses the gate, ramp, corridor and assigned chair. At dismissal the line takes the public verge, waits at a simulated crossing of РБ08 and continues onto the far verge toward Деҳбаланд. The checked route extends 78 m from the site. It is not a walk to any particular home; a real zebra crossing at this coordinate has not been surveyed. The separate six-hundred-metre path survey and optional homestead placements are not part of this feature.

## Reproduction

All of these are QA scripts, outside the Android shipping files. Run on a locally exported, exact Android-preset pack in desktop Godot 4.6.3 with a matching native desktop extension install. Android exports GDScript to bytecode; the stock world and shipped scripts are retained byte-for-byte when adding separate QA scripts. A headless run is functional evidence, not a frame-rate result.

* For a normal Solo title → live school traversal on the byte-preserved QA pack, use the external `stock_school_and_traffic.gd`. Its only interventions are the observer's position, time of day and native title touch; it never moves a pupil or car. It records all 21 door thresholds in both directions, the seats and far curb, one identity per physical representation, frame-to-frame displacement and the mobile mesh cap. The monitoring loop also counts any real regional car hull close to a crossing pupil.
* For an independent compound track, run `packaged_school_traffic_check.gd` against the shipping PCK. The production regional Opel/Corolla code drives through a controlled, level strip under native collision; the real pupil gap detector is sampled. This is not the mapped world.
* `res://qa/district_people/friends_classroom.gd` compares two independent passive classroom renderers with the same room clock. Do not infer network-replicated pupil walks or a public-Internet test from this component check.
* For the image, start the QA-augmented pack using `rural_lesson_capture.gd` in desktop GLES, set OROM_CAPTURE to an existing output directory and pass `-- --android-safe-profile`. It uses the original in-game first-person camera, seats, lighting, and town menu. It does not instantiate any display actors or add lighting. A single younger classroom is visible; there are two classrooms in the live scene. The WebP is lossless and preserves the PNG's RGB pixels. Repeated faces and flat interior lighting remain visible. This is not a GTA parity or hardware result.

See `verified.json` for build identities, the observed test outputs and scope.
