extends Node3D
## Only this local response fixture owns pad geometry and bounded effect state.
const Profile = preload("res://profile.gd")
const Pool = preload("res://cue_pool.gd")
const G := 9.81
const DT := 1.0 / Profile.TICK_HZ
const MAX_STONE_TICKS := 120
const MAX_SKIPS := 2
const MAX_TICK := 36_000
const MASK := 1
const INACTIVE := -10_000
var pool := Pool.new()
var terrain: StaticBody3D
var terrain_mesh: ArrayMesh
var water_y := 0.0
var tick := 0
var ready_to_step := false
var step_at := [INACTIVE, INACTIVE]
var step_p := [Vector2.ZERO, Vector2.ZERO]
var stone_mode := "idle"
var stone_p := Vector3.ZERO
var stone_v := Vector3.ZERO
var stone_age := 0
var skips := 0
var last_event := {}
var query_count := 0

func setup(level: float = 0.0) -> bool:
 if terrain != null or not is_finite(level) or level not in [0.0, 0.12]:
  return false
 water_y = level
 pool.prepare()
 terrain_mesh = Profile.mesh()
 terrain = StaticBody3D.new()
 terrain.collision_layer = MASK
 terrain.collision_mask = 0
 var shape := CollisionShape3D.new()
 shape.shape = terrain_mesh.create_trimesh_shape()
 terrain.add_child(shape)
 add_child(terrain)
 return true

func _ray(a: Vector3, b: Vector3) -> Dictionary:
 var params := PhysicsRayQueryParameters3D.create(a, b, MASK)
 query_count += 1
 var hit := get_world_3d().direct_space_state.intersect_ray(params)
 if hit.is_empty() or hit.collider != terrain:
  return {}
 return hit

func ground(xz: Vector2) -> Dictionary:
 if not ready_to_step or not Profile.contains(xz):
  return {}
 return _ray(Vector3(xz.x, 4.0, xz.y), Vector3(xz.x, -4.0, xz.y))

func _contact(kind: String, at: Vector3, strength: float) -> void:
 pool.put(1, tick, at, Vector3.UP, 0.0, strength, kind)
 if strength >= 0.48:
  pool.put(2, tick, at, Vector3.UP, 0.0, strength, kind)

func foot(xz: Vector2, side: int, yaw: float, speed: float) -> Dictionary:
 if not ready_to_step or tick > MAX_TICK or side not in [-1,1] or not is_finite(yaw) \
   or absf(yaw) > TAU or not is_finite(speed) or speed < 0.15 or speed > 4.0 \
   or not Profile.contains(xz):
  return {"kind":"reject"}
 var lane := (side+1)/2
 if tick - step_at[lane] < 9 or (tick - step_at[lane] < 30 and xz.distance_to(step_p[lane]) < 0.08):
  return {"kind":"duplicate"}
 var hit := ground(xz)
 if hit.is_empty() or hit.normal.y < 0.88:
  return {"kind":"unsupported"}
 step_at[lane] = tick
 step_p[lane] = xz
 var p: Vector3 = hit.position
 var depth := water_y-p.y
 var cat := Profile.category(depth)
 if cat in ["dry", "wet"]:
  pool.put(0,tick,p,hit.normal,yaw,speed/4.0,cat,side)
 elif cat == "water":
  _contact("wade",Vector3(p.x,water_y,p.z),clampf(speed/4.0,0.13,0.9))
 return {"kind":cat,"p":p,"depth":depth,"side":side,"tick":tick}

func launch(start: Vector3, velocity: Vector3) -> bool:
 if not ready_to_step or tick > MAX_TICK-MAX_STONE_TICKS or stone_mode == "flying" \
   or not start.is_finite() or not velocity.is_finite() or start.y < water_y+0.045 \
   or start.y > water_y+2.0 or velocity.length() > 12.0 or not Profile.contains(Vector2(start.x,start.z)):
  return false
 var hit := ground(Vector2(start.x,start.z))
 if hit.is_empty() or hit.position.y >= start.y-0.025:
  return false
 stone_mode = "flying"
 stone_p = start
 stone_v = velocity
 stone_age = 0
 skips = 0
 return true

func _stone_event(kind: String, p: Vector3, v: Vector3, depth: float, fraction: float) -> Dictionary:
 var speed_xz := Vector2(v.x,v.z).length()
 return {"kind":kind,"p":p,"depth":depth,"tick":tick,"skip_count":skips,
  "fall_speed":-v.y,"planar_speed":speed_xz,"segment_fraction":fraction}

func _advance_stone() -> void:
 if stone_mode != "flying":
  return
 stone_age += 1
 if stone_age > MAX_STONE_TICKS:
  stone_mode = "idle"
  last_event = _stone_event("expired",stone_p,stone_v,0.0,0.0)
  return
 var v_end := stone_v + Vector3.DOWN*G*DT
 var p_end := stone_p+(stone_v+v_end)*(DT*0.5)
 if not Profile.contains(Vector2(p_end.x,p_end.z)):
  stone_mode = "idle"
  last_event = _stone_event("out",stone_p,stone_v,0.0,0.0)
  return
 if p_end.y >= water_y:
  var bank_hit := _ray(stone_p,p_end)
  if not bank_hit.is_empty():
   stone_mode = "idle"
   last_event = _stone_event("bank",bank_hit.position,v_end,water_y-bank_hit.position.y,0.0)
   return
  stone_p = p_end
  stone_v = v_end
  return
 # This segment goes below the hydrostatic level. Resolve the water-height
 # crossing before any seabed ray can turn it into a false ground impact.
 var frac := clampf((stone_p.y-water_y)/(stone_p.y-p_end.y),0.0,1.0)
 var p := stone_p.lerp(p_end,frac)
 p.y = water_y
 var v := stone_v.lerp(v_end,frac)
 var bank_hit := _ray(stone_p,p)
 var bed := ground(Vector2(p.x,p.z))
 if not bank_hit.is_empty() or bed.is_empty() or water_y-bed.position.y < Profile.GUARD_M:
  stone_mode = "idle"
  last_event = _stone_event("bank_or_guard",p,v,0.0,frac)
  return
 var depth: float = water_y-bed.position.y
 var speed_xz := Vector2(v.x,v.z).length()
 var soft := -v.y >= 0.18 and -v.y <= speed_xz*0.33
 if skips < MAX_SKIPS and depth >= Profile.SKIP_DEPTH_M and speed_xz >= 2.8 and soft:
  skips += 1
  last_event = _stone_event("skip",p,v,depth,frac)
  _contact("skip",p,clampf(-v.y*0.42,0.42,0.75))
  stone_p = p+Vector3.UP*0.0005
  stone_v = Vector3(v.x*0.66,-v.y*0.44,v.z*0.66)
 else:
  stone_mode = "idle"
  last_event = _stone_event("sink",p,v,depth,frac)
  _contact("sink",p,clampf(-v.y*0.65+0.27,0.48,1.0))

func advance() -> bool:
 if terrain == null or not terrain.is_inside_tree() or tick >= MAX_TICK:
  return false
 ready_to_step = true
 tick += 1
 last_event = {}
 pool.age()
 _advance_stone()
 return true
