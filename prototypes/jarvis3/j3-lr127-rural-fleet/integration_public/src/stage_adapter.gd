extends RefCounted
## Only the new fictional public yard namespace. No former registry, owner, save or real place.
const Vehicle := preload("stage_vehicle.gd")
const Visual := preload("stage_visual.gd")
const Condition := preload("../../runtime/condition/vehicle_condition.gd")
const KEYS := ["instance_id","model_key","trim_id","fictional_plate","paint","paint_rgb_hex","position_xz_m","yaw_rad","scope"]
var _catalog := Visual.new()
var _condition := Condition.new()
var _roster: Dictionary = {}
var _live: Dictionary = {}

func _init() -> void:
 var f: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/detached_registry.json"))
 if not f is Dictionary or f.get("schema")!="orom.lr127.public-synthetic-yard/1" or f.get("stock_authority")!=false or not f.get("instances") is Array or f.instances.size()!=24:
  return
 for i in f.instances.size():
  var row: Variant=f.instances[i]
  var key: String="lr127_detached_demo%02d"%(i+1)
  if not row is Dictionary or row.size()!=KEYS.size() or row.get("instance_id")!=key or row.get("fictional_plate")!=("OROM-YARD-%03d"%(i+1)) or row.get("scope")!="synthetic_yard":
   _roster.clear()
   return
  for k in KEYS:
   if not row.has(k):
    _roster.clear()
    return
  _roster[key]=row

func prewarm() -> bool:
 var covered := {}
 for row: Dictionary in _roster.values():
  if not covered.has(row.model_key):
   if not _catalog.warm(row.model_key):
    return false
   covered[row.model_key]=true
 return covered.size()==8

func spawn(row: Dictionary) -> RigidBody3D:
 var id: Variant = row.get("instance_id")
 if not id is String or not _roster.has(id) or _live.has(id) or row!=_roster[id]:
  return null
 var b := Vehicle.new()
 if not b.init_stage(_roster[id],_catalog,_condition) or b.trim_id!=row.trim_id:
  b.free()
  return null
 _live[id] = weakref(b)
 return b

func _managed(b: RigidBody3D) -> bool:
 return is_instance_valid(b) and b is Vehicle and _live.has(b.instance_id) and _live[b.instance_id].get_ref()==b

func set_control(b: RigidBody3D, throttle: float, brake: float, steer: float, park: bool, rain: float) -> bool:
 return _managed(b) and b.request_control(throttle,brake,steer,park,rain)

func observe(b: RigidBody3D) -> Dictionary:
 return b.observed() if _managed(b) else {}

func spawn_height(b: RigidBody3D) -> float:
 return b.get_spawn_origin_height_m() if _managed(b) else 0.0
