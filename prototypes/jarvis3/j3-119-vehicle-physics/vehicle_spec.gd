extends RefCounted
## Independent tuned prototype parameters, not OEM specifications.
const SURFACES := {
 "asphalt": Vector3(0.90, 0.61, 0.016),
 "gravel": Vector3(0.65, 0.48, 0.035),
 "sand": Vector3(0.43, 0.31, 0.078),
}
const FIRST_PARTY_CLASSES := {
 "farm_pickup": {
  "mass_kg": 1475.0, "size_m": Vector3(1.72,0.64,3.84), "com_m": Vector3(0,-0.10,0.06),
  "track_m":1.48, "wheelbase_m":2.46, "wheel_radius_m":0.335, "wheel_inertia":1.75,
  "spring_n_m":33000.0, "damper_n_s_m":4100.0, "travel_m":0.37,
  "peak_torque_nm":245.0, "front_drive_share":0.45, "final_drive":4.15,
  "gears":[3.65,2.02,1.38,1.0,0.82], "reverse":3.36,
  "front_brake_nm":1550.0, "rear_brake_nm":1080.0, "parking_brake_nm":1950.0,
  "drag_force_factor":0.54, "steer_deg": 31.0,
 },
 "small_utility": {
  "mass_kg":930.0, "size_m": Vector3(1.49,0.61,3.15), "com_m": Vector3(0,-0.09,-0.035),
  "track_m":1.29, "wheelbase_m":2.07, "wheel_radius_m":0.29, "wheel_inertia":1.05,
  "spring_n_m":23500.0, "damper_n_s_m":3200.0, "travel_m":0.33,
  "peak_torque_nm":148.0, "front_drive_share":1.0, "final_drive":4.44,
  "gears":[3.54,1.94,1.32,1.0,0.79], "reverse":3.25,
  "front_brake_nm":1120.0, "rear_brake_nm":680.0, "parking_brake_nm":1370.0,
  "drag_force_factor":0.41, "steer_deg":34.0,
 },
}
