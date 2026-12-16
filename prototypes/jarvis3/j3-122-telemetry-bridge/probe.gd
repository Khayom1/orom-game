extends "res://vehicle_body.gd"
## Observer of the pinned, detached dynamics. Controls on row i describe [i, i+1).
## The final row closes the last interval; no forces are overridden.
const WARMUP := 150
const INTERVALS := 480
const HZ := 60
var callbacks := 0
var rows: Array = []
var failed := ""
var first_frame := -1

func _command(i: int) -> Array:
 if i < 0 or i >= INTERVALS:
  return [0, 0, 0]
 if i < 156:
  return [8200, 0, 1600 if i >= 60 else 0]
 if i < 180:
  return [0, 2500, 0]
 if i < 300:
  return [0, 9500, 0]
 if i < 414:
  return [-6900, 0, 0]
 return [0, 9100, 0]

func _mm(v: Vector3) -> Array:
 return [roundi(v.x * 1000.0), roundi(v.y * 1000.0), roundi(v.z * 1000.0)]

func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
 var i := callbacks - WARMUP
 callbacks += 1
 var command := _command(i)
 var accepted := set_driver(command[0] / 10000.0, command[1] / 10000.0,
   command[2] / 10000.0, i < 0, 0.0)
 # Preserve real pinned force integration even during warm-up and after capture.
 super(state)
 if not accepted:
  failed = "fixture input rejected"
 if not failed.is_empty() or i < 0 or i > INTERVALS:
  return
 var frame := Engine.get_physics_frames()
 if i == 0:
  first_frame = frame
 var center := state.transform * state.center_of_mass_local
 var velocity := state.linear_velocity
 if not center.is_finite() or not velocity.is_finite() or not is_finite(state.step):
  failed = "non-finite trajectory"
  return
 if frame != first_frame + i or absf(state.step - 1.0 / HZ) > 0.0000001:
  failed = "non-contiguous physics clock"
  return
 var normal_load_n: Array = []
 for wheel in latest_wheels:
  if not wheel.has("load_n") or not is_finite(wheel.load_n) or wheel.load_n < 0.0:
   failed = "invalid modeled load"
   return
  normal_load_n.append(roundi(wheel.load_n))
 if normal_load_n.size() != 4 or rows.size() != i:
  failed = "incomplete model observation"
  return
 rows.append([frame, roundi((frame - first_frame) * 1000000.0 / HZ),
   roundi(state.step * 1000000.0), _mm(center), _mm(velocity),
   [roundi(gas_pedal * 10000), roundi(brake_pedal * 10000), roundi(steering_input * 10000)],
   selected_gear, contact_count, collision_count, normal_load_n])
