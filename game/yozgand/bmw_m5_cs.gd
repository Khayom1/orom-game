extends RefCounted
## One real, licensed Solo car and its local Panj parking anchor.
## Art seats measured/calibrated against the supplied F90 cabin, in the
## wheelbase-centred stage datum used by LR127 (not the CG or body world origin).
const MODEL := "bmw_m5_cs"
const ROW := {"model_key":MODEL,"trim_id":"bmw_m5_cs_f90_2021_8at","paint":"frozen_deep_green","paint_rgb_hex":"#306247","instance_id":"panj_bmw_m5_cs"}
const ASSET_PATH := "res://assets/panj_bmw/BMW-M5-CS.gltf"
const WHEEL_NAMES := ["BMW_Wheel_FL","BMW_Wheel_FR","BMW_Wheel_RL","BMW_Wheel_RR"]
const MODEL_Z := .10685
const SEATS := [Vector3(-.39,.39,.087),Vector3(.39,.39,.087),Vector3(-.41,.40,1.027),Vector3(.41,.40,1.027)]
const HANDLE_X := [.94,.94]
const HANDLE_Y := [.81,.85]
const HANDLE_Z := [.15,1.10]
const CABIN_EYE := Vector3(0.,.66,-.12)
const PARK_LOCAL := Vector3(29.25,0.,-81.55)
const PARK_SLOTS := [Vector3(30.75,0.,-81.64),Vector3(27.75,0.,-81.64),Vector3(33.75,0.,-81.64),Vector3(24.75,0.,-81.64)]
