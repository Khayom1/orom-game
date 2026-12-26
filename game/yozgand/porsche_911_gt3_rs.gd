extends RefCounted
## Exact CC0 WillItBlender 992.1 derivative, wheelbase-centred native Godot datum.
## Two true bucket seats only. No fake rear seat / ownership packet. Solo-only
## until an explicit new LAN vehicle identity/handshake is implemented and tested.
const MODEL := "porsche_911_gt3_rs"
const ROW := {"model_key":MODEL,"trim_id":"porsche_992_1_gt3_rs_2023_pdk7","paint":"carrara_white_carbon","paint_rgb_hex":"#ebece7","instance_id":"panj_porsche_911_gt3_rs"}
const NEAR_PATH := "res://assets/panj_porsche/Porsche-GT3-RS-near.gltf"
const FAR_PATH := "res://assets/panj_porsche/Porsche-GT3-RS-far.gltf"
const WHEEL_NAMES := ["Porsche_Wheel_FL","Porsche_Wheel_FR","Porsche_Wheel_RL","Porsche_Wheel_RR"]
const CALIPER_NAMES := ["Porsche_Caliper_FL","Porsche_Caliper_FR","Porsche_Caliper_RL","Porsche_Caliper_RR"]
const SEATS := [Vector3(-.346,.400,.14),Vector3(.346,.400,.14)]
# Actual flush door release components measured at source .315 / .837 / .685m.
const HANDLE := Vector3(.842,.689,.315)
# Absolute visual-datum positions, independent of the cushion and its rail.
# -Z is forward. The former driver camera sat only 86 mm behind the rim
# centre, so the entire steering wheel was below the screen on a phone.
const DRIVER_VIEW := Vector3(-.346,1.095,.316)
const PASSENGER_VIEW := Vector3(.346,1.095,.316)
const DRIVER_PITCH := -.32
const PASSENGER_PITCH := -.12
const STEERING_CENTRE := Vector3(-.351,.802,-.106)
const STEERING_AXIS := Vector3(0.,.31021723,.95066565)
const STEERING_RATIO := 14.1
const LOADED_RADII := Vector2(.339,.353)
const PARK_SLOTS := [Vector3(27.75,0.,-81.64),Vector3(30.75,0.,-81.64),Vector3(24.75,0.,-81.64),Vector3(33.75,0.,-81.64)]
