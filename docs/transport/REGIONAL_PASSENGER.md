# Ёзғанд ↔ Панҷ optional passenger taxi (Solo candidate)

Separate from the existing western neighbourhood taxi and Panj market/civic taxi. The district trip uses the original right-hand commuter tracks and a separate pullout 24 route metres before the regional terminal, 2.70 m outside the local taxi’s running line. The village endpoints are **gameplay rank-and-alight locations on the existing mapped public street**, not claims that permanent taxi bays were surveyed in the real village. They are north of the separate school route. The four privately owned cars, Friends protocol, saved content and HUD layout are unchanged.

This is a hire by touch through the existing right-side door icon, not an extra button, a timetable sampler, or an instant map transfer. The cab only materializes out of camera view and within 18 m of a pedestrian approaching its rank. A boarded passenger follows the actual native collision body and cannot steer it. The established passenger controller disallows dropping a passenger into an obstructed verge, and city turnaround reuses the same chassis only if the terminal and return pose agree. On village return the departing car clears the stop along the remaining mapped street while the new opposite-direction rank can be reoffered. No off-route reset or skipped road segment is used to rescue a stopped trip.

Reproduce in a locally hydrated 80ef1df checkout with the candidate:
```sh
python3 tools/refresh_district_export.py --check
godot --headless --path . --script res://qa/yozgand_shuttle_track_contract.gd
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_passenger.gd -- --android-safe-profile --local-smoke
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_passenger.gd -- --android-safe-profile --panj-smoke
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_passenger.gd -- --android-safe-profile
```

To prove the local route still runs with the regional cab parked, use `godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_rank_coexist.gd -- --android-safe-profile`.

The last round-trip gate is both full trips on the same physically driven car. No model count, physical phone FPS, Internet or broad game-readiness claim follows from the scope.

[Verified village-end smoke](REGIONAL_PASSENGER_SMOKE.json): ordinary grounded approach 5.37 m (150/150 floor samples), rejected cancelled gesture, then one valid touch in the existing door icon. The player rode the same visible cab 190.00 m without relocation and all 254 native wheel-support samples passed. Title return while moving now clears the passenger lease without a detached transform warning. This is not the two-leg acceptance.

[Initial full uninterrupted two-leg proof before the separate pullout](REGIONAL_PASSENGER_FULL.json): native Solo 18/18. A real touch passenger travelled 7,319.11 m from Ёзғанд to Панҷ and 7,438.75 m back in the **same** taxi. They got out on the right at both ends, walked normally to the Panj door, and re-boarded with a new valid touch. All 10,510 sampled wheel-support checks passed; no engine warnings or errors on this full run. The same exact four privately owned Opel/Corolla bodies were present before and after. Independent Panj boarding smoke was also 11/11 (391/391 support), distinct from the end-to-end proof. A separate legacy-taxi compatibility check is not covered by this receipt.

### Separate Panj pullout

The initial complete trip used a stopped berth on the shared running strip. Exact stock 80ef's old local taxi passed 14/14, but an otherwise identical 80ef QA replay with the initial shuttle source stalled at the occupied local lane around 66.58 m. The optional lane is not promoted on that evidence. The correction parks the waited car 2.70 m outside the local circuit centerline. The regional cab approaches and returns through a low-speed, smoothed 14 m pullout on either side of the stationary position, preserving supported geometry, one continuous chassis and the original old route. Neither the local taxi nor its two curb stops was modified. The game-level shoulder is not a surveyed right-of-way.

[Packed two-cab coexistence proof](REGIONAL_PASSENGER_COEXIST.json): corrected native 7/7 with both cabs physically present for 4,069 simulation ticks. Both original market stops and 174.84 m wheel travel; measured two-cab minimum spacing 2.7005 m, parked taxi movement 0 m. All prior owned cars retained. No errors or warnings in this packed test; earlier headless-only thread faults are not declared solved.

[Corrected full final trip](REGIONAL_PASSENGER_FINAL.json): **18/18**, 7,318.72 m to Panj and 7,437.97 m back, 10,508/10,508 supported samples. Same cab re-boarded at the physically separated pullout; safely out on the right at both destinations; all four original owned instances unchanged. No gameplay errors. A generic ObjectDB exit warning after the successful final assertion is still undiagnosed; the packed short Panj and active paired-cab suites emitted neither warnings nor errors. This is the preferred pullout-corrected proof, not a release or a handset/Friends claim.

[Direct 51d scheduler compatibility](REGIONAL_PASSENGER_51D.json): exact baseline retains its 594 selections and adds only the optional shuttle script. With both live cabs present the old Panj loop passes 7/7 (174.84 m; minimum separation 2.7005 m). Panj right-door touch, supported 189.21 m start of return and clean mid-ride title exit pass 11/11. Route/join math passes 16/16. Earlier full-ride shutdown-only warning remains open and is not a gameplay crash; the longer diagnostic was stopped to prioritize release qualification. This sibling is held, not merged, and no APK is published.

[Held 8b330db six-home scheduler compatibility](REGIONAL_PASSENGER_8B.json): frozen 8b pack with the three byte-identical optional taxi gameplay sources, explicit Android selections 613→614, no online/save/home/terrain changes. Existing city taxi passed both original stops and 174.84 m while the optional parked cab remained present (7/7, minimum separation 2.7005 m; no errors/warnings). A separate passive native observation reproduced a distinct **village-side** limitation: the waiting cab occupied the first 4.50 m of the outbound path. The normal scheduled commuter was admitted off-camera at 6.12 m after 1.20 game minutes (1.20 real simulation seconds). This was not a sustained jam or unsafe intrusion, but this on-road rank remains held pending a verified full-size pullout. Earlier shutdown-only warning remains separately undiagnosed.
