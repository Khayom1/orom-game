# Ёзғанд civic phase 1: three usable local scenes, three more homes

The three buildings occupy their designated [local masterplan parcels](yozgand-masterplan/README.md) only in isolated tests. They are not installed in production and do not change the civic center at Panj or anyone’s enrollment or routine. Godot 4.6.3 fresh scene load verified all 3 buildings and all 3 houses from these exact source files.

| Asset | Scene | Native physical QA | Source runtime bytes |
|---|---|---:|---:|
| Small school | assets/panj_yozgand/small_school/school.tscn | 65 waypoints through gate, classrooms, WC and yard with wide capsule; 24 seat anchors | 1,105,814 |
| Small shop | assets/panj_yozgand/shop/shop.tscn | 24 navigation/collision checks; customer exit and separate goods entrance | 601,488 |
| Neighborhood mosque | assets/panj_yozgand/mosque/mosque.tscn | 16 continuous waypoints; 6 collision/ray checks | 695,974 |
| Home #133 / H17 | assets/panj_housing/H17/house.tscn | 62 points; local −Z frontage maps by yaw π | 1,409,108 |
| Home #135 / H19 | assets/panj_housing/H19/house.tscn | 48 continuous points with stock capsule | 1,130,701 |
| Home #136 / H20 | assets/panj_housing/H20/house.tscn | 69 continuous points with stock capsule | 1,161,299 |

Small school local scene origin: (−14, 0, 25), gate is its local origin; two rooms of 12 seats, handwashing, toilet, play and expansion plot. Shop local origin: (−22.5, 0, −19.5), yaw 0. Mosque origin: identity, its geometry already uses village-local coordinates. Values are X/Y/Z, not world-map coordinates.

All counts above are local tests; no APK or installed bytes, handset performance, or >80 acceptance claim. Sixteen of twenty assigned Ёзғанд homes now exist as test assets. A whole-village test is in progress; local overhang and current terrain/seam issues must be resolved before assigning world placements.
