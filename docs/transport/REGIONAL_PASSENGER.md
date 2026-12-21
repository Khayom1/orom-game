# Ёзғанд ↔ Панҷ optional passenger taxi (Solo candidate)

Separate from the existing western neighbourhood taxi and Panj market/civic taxi. The district trip uses the original right-hand commuter tracks and a separate existing curb segment 24 route metres before the regional terminal, away from the Panj market taxi’s active berth. The village endpoints are **gameplay rank-and-alight locations on the existing mapped public street**, not claims that permanent taxi bays were surveyed in the real village. They are north of the separate school route. The four privately owned cars, Friends protocol, saved content and HUD layout are unchanged.

This is a hire by touch through the existing right-side door icon, not an extra button, a timetable sampler, or an instant map transfer. The cab only materializes locally and out of camera view. A boarded passenger follows the actual native collision body and cannot steer it. The established passenger controller disallows dropping a passenger into an obstructed verge, and city turnaround reuses the same chassis only if the terminal and return pose agree. On village return the departing car clears the stop along the remaining mapped street while the new opposite-direction rank can be reoffered. No off-route reset or skipped road segment is used to rescue a stopped trip.

Reproduce in a locally hydrated 80ef1df checkout with the candidate:
```sh
python3 tools/refresh_district_export.py --check
godot --headless --path . --script res://qa/yozgand_shuttle_track_contract.gd
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_passenger.gd -- --android-safe-profile --local-smoke
godot --headless --path . --fixed-fps 60 --script res://qa/yozgand_shuttle_passenger.gd -- --android-safe-profile
```

The last gate is both full trips on the same physically driven car. No model count, physical phone FPS, Internet or broad game-readiness claim follows from the scope.

[Verified village-end smoke](REGIONAL_PASSENGER_SMOKE.json): ordinary grounded approach 5.37 m (150/150 floor samples), rejected cancelled gesture, then one valid touch in the existing door icon. The player rode the same visible cab 190.00 m without relocation and all 254 native wheel-support samples passed. Title return while moving now clears the passenger lease without a detached transform warning. This is not the two-leg acceptance.
