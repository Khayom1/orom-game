# BMW M5 CS physics: measured inputs, estimates and OROM tests

## Factory anchors
Use the [BMW M5 CS specification sheet, page 1](https://www.press.bmwgroup.com/poland/article/attachment/T0324978PL/470974#page=1)
and [page 2](https://www.press.bmwgroup.com/greece/article/attachment/T0324970EL/470779#page=2).
The car is **1,825 kg DIN / 1,900 kg EU unladen**; the OROM driving fixture assumes
the EU mass. Wheelbase 2,982 mm; front/rear tracks 1,625/1,594 mm; clearance
119 mm; max engine power 467 kW at 6,000 rpm; torque 750 N·m at 1,800–5,950 rpm;
gear ratios 5.000, 3.200, 2.143, 1.720, 1.313, 1.000, 0.823, 0.640,
reverse 3.478, final drive 3.154; stock tyres 275/35 R20 and 285/35 R20;
0–100 km/h 3.0 s and limited 305 km/h in factory tests. Use approximately
0.80 m² for drag area (0.33 × 2.42 m²). Mass is not guessed.

Actual tyre temperature, grip-dependent coefficient, loaded radius, mass
distribution/inertia, spring/damping response, rolling coefficient, gear loss,
downforce and transient traction control are not supplied for this game.
Keep scenario assumptions visibly separate from published specs.

## Road loads and contact
The standalone `tools/bmw_road_load.py` calculator separates aerodynamic
resistance ½ρCdA·v², rolling resistance crr·m·g·cosθ, and slope load m·g·sinθ.
It calculates steady wheel power (resistance × speed), not acceleration or
safe operating speed. Values below use ρ=1.225 kg/m³, crr=0.013 and 1,900 kg.
These inputs describe an eventual game test fixture, not highway guidance.

| Speed (km/h) | Level wheel kW | 10% uphill wheel kW | 20% uphill wheel kW |
|---:|---:|---:|---:|
| 50 | 4.7 | 30.4 | 55.4 |
| 100 | 17.2 | 68.7 | 118.6 |
| 150 | 45.5 | 122.7 | 197.6 |

The supplied 30 m Panj elevation grid and existing OSM street geometry give a
coarse slope check, not surveyed pavement: 1,665 centerline segments at least
30 m long in the selected main/local classes, 95th percentile absolute grade
2.28%, sampled maximum 5.43%. This dataset resolves no road humps, curb ramps
or local airborne launch points. Short features must come from authored
collision geometry and are design estimates.

For the ideal point-mass at a smooth convex crest, the remaining normal
support per mass is `g·cos(grade) - speed²/radius`. There is no universal jump
speed. Ground probing/contact and the actual simulated shape decide whether
tyre forces apply. This is not measured BMW suspension, a mapping of real
Panj jump spots or an Android gameplay assessment.
