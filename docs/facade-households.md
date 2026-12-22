# Fictional game households at exterior-only doors

The housing register binds **300 game occupants to 300 distinct rendered residential envelopes** in Solo: 79 in the original Yozgand area, 99 in its western/Dehbaland approach, and 122 around Panj. These are **not** census data, known owners, real-world addresses or a survey. The modelled buildings are still sealed exteriors. Named households, classrooms and service workers retain separate ownership; no one is hired by this system. It does not change the driving AI, schools, vehicles, jobs or physical road widths.

The catalogue is compiled from the same footprint overrides, longest wall and seeded door bay as the renderer. It rejects sheds, civic and original family properties and obstructed approaches. Each doorstep connects along a specific road verge to an actual second inhabited doorstep; private roles and workplaces are not invented. Visitor and host take opposite visit days. A household is logically occupied even when nobody is on the street. At night the records remain, not a crowd of waiting NPC bodies.

Both directions use the same actual walkable route and actor ID. Visible figures walk with a normal character capsule; they cannot pass through closed shell collision. A small open-sided privacy screen in front of each chosen facade gives them a place to pass out of sight at its existing door. A visible person is not removed at the threshold until out of sight: if a player deliberately peers around the screen the resident waits. There is no enterable room, unlocked door, cutscene or player button. Neither screen nor route claims an opening in a real residence.

Only local 48 m blocks mount a shared panel draw and nearby box collision. Virtual households have no physics body at home. At most three household walkers share the existing seven-person district budget; a faked population of 300 animated skeletons is not created. The runtime checks support and solids ahead, tries small collision-checked detours without stepping into the carriageway, or retraces safe steps when an unexpected obstruction prevents a passage. The observer and actual collision can make a given trip stay virtual. This is not a claim of an Android frame-rate measurement, use in Friends, or a full code-path validation of every trip on a physical device.

- Rebuild: `python3 tools/population/compile_home_routes.py`
- Independent source/geometry audit: `python3 qa/district_people/test_facade_registry.py`
- Clock/identity fixture: `qa/district_people/facade_clock.gd`
- Stock title → Solo, physical observer, streamed locations and real actor walking: `qa/district_people/facade_daily.gd`
