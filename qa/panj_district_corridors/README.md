# Panj proposed road-corridor screening fixture

Feature-only. No OROM source changes, no terrain enlargement, no driving test,
no published map/destination markers, no world transforms. The two arms must
leave the existing Panj civic hub (internal site `chashmasor`) in opposite
directions. Village-side assignment and both future world gates remain null.
The H18 trial location is not Yozgand.

## Reproduce

1. Use `../panj_district_route_survey/survey.py` to get `survey.json` from
   the pinned build. Its five checked inputs match
   `3865ebd288784983e529bf129bcb42704f5474de`.
2. From this directory:

   ```sh
   python3 validate.py --game /path/to/orom --godot /path/to/Godot_4.6.3 \
     --survey ../panj_district_route_survey/survey.json --out validation.json
   python3 check_controls.py --game /path/to/orom --godot /path/to/Godot_4.6.3 \
     --survey ../panj_district_route_survey/survey.json --out validation-controls.json
   ```

The validator imports the real GDScript in an isolated temporary directory. It
probes center and both 6 m verges every ≤2 m in the existing half-open
streaming rectangle. The edge is a limit, not new measured terrain; no values
beyond that rectangle are sampled. Output reports distances **to** the road
graph using the same starting point near Panj school. The proposed lengths
are X/Z centerline lengths, not drive tests or final graded road lengths.

## What the probes show

| Existing exit / feature-only option | Existing 3D road from Panj to tie | Provisional X/Z length in existing terrain | Nominal unmeasured remaining after that | Raw grade and conflict flags |
|---|---:|---:|---:|---|
| Decreasing Z: valley west turnout, upstream of original shore village | 1,318.54 m | 573.97 m | 1,107.49 m | Up to 38.56%; needs local earthwork or realignment. The tested window has no wet probe and avoids the old shore/village footprint. |
| Increasing Z: continue past ridge motor terminal | 1,131.08 m | 465.45 m | 1,403.47 m | Up to 27.94%; within 10.20 m of protected trailhead at tie. Not suitable as drawn. |
| Increasing Z: fork one node earlier, leave terminal access intact | 1,066.06 m | 287.98 m | 1,645.97 m | Up to 18.59%; no protected landmark flagged, still needs grading/rerouting. Better option to survey, not picked as final. |

All three centerlines are hard-held: missing outside-boundary water, grade,
ground, gate access, actual travel distance and streaming. In the surveyed
window there are 674 center stations and 1,348 verge probes in total.
No motor or pedestrian crossing is designed; protection zones are screens
rather than proofs of traffic compatibility. A raw ground-grade flag does not
assert the road couldn't be engineered, and no wet point in a narrow sample
does not prove DRY LAND for an entire pad or flood safety.

## Whole settlements, without world coordinates

- **Yozgand:** 20 lots; lot-only envelope 152×146 m; use at least 216×176 m
  for this draft including margins, a lane mouth and room for future services.
- **Debland:** 20 lots; lot-only envelope 153.25×159.50 m; draft 251.25×189.50 m
  incl. margins and service space with a separate 44×36 m **unbuilt planning
  school lot**. No school model, class routes or timetable changed here.
- The validator inspected all 40 non-overlapping lots and their registered
  gates; each gate is 2 m outside the local carriageway edge. Planned west
  connector ties both streets to the one provisional local gate. Coordinates
  are village-local only; the validator rejects real world assignments.

## Before combining into a playable district

1. Survey both extra terrain tails, not just a gate point. Preserve all old
   terrain edges, water, public locations and roads. Keep the ridge foot trail
   separate and confirm the turnout can accommodate the necessary vehicles.
2. Fit each entire oriented reservation, with real drainage and gates; use a
   ≤4 m survey grid for initial water/grade screening then refine at plot
   edges and drains. Draft thresholds are design screens, not standards.
   Plan water crossings only if required with verified dry support.
3. Measure drivable routes to both actual gates from the same civic origin;
   planning tolerance here is 2,850–3,150 m and stretches cannot be counted
   by repeating a loop. Walk all 40 paths to the local lanes and verify Debland
   school access.
4. Profile physics and visual streaming while driving across old and new
   seams, from both directions. Use the current 64 m cells, but recheck the
   region index, road/water queries, coverage texture/backdrop size, pins,
   observer/cell residence, route/hub UI and resident scheduling. A larger
   bounding rectangle alone is not an implementation. Preserve current
   performance and measure on a real phone before claiming mobile acceptance.
