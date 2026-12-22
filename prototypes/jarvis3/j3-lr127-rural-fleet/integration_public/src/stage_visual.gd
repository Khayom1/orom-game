extends RefCounted
## Read-only art catalog; artifact resources shared across instances, never collisions.
const WHEELS := ["front_left","front_right","rear_left","rear_right"]
const ROLES := ["body_near","body_far","interior_near","wheel_near","wheel_far"]
var models: Dictionary = {}
var palette: Dictionary = {}
var _mesh_cache: Dictionary = {}
var _paint_cache: Dictionary = {}

func _init() -> void:
 var x: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://generated/manifest.json"))
 if x is Dictionary and x.get("schema") == "orom.lr127.vehicle-art/1" and x.get("no_engines_bays_or_mechanical_internals") == true:
  models = x.get("models",{})
  palette = x.get("palette_hex",{})

func _mesh(model: String, role: String) -> Mesh:
 var key := model + "/" + role
 if _mesh_cache.has(key):
  return _mesh_cache[key]
 if role not in ROLES or not models.has(model):
  return null
 var path: String = models[model].files[role].path
 if path != "res://generated/" + model + "/" + role + ".gltf":
  return null
 var scene := ResourceLoader.load(path,"PackedScene") as PackedScene
 if scene == null:
  return null
 var tmp := scene.instantiate()
 var mesh: Mesh = null
 if tmp is MeshInstance3D:
  mesh = tmp.mesh
 else:
  var children := tmp.find_children("*","MeshInstance3D",true,false)
  if children.size() == 1:
   mesh = (children[0] as MeshInstance3D).mesh
 tmp.free()
 if mesh != null:
  _mesh_cache[key] = mesh
 return mesh

func warm(model: String) -> bool:
 for role in ROLES:
  if _mesh(model, role) == null:
   return false
 return true

func _mesh_child(where: Node3D, label: String, mesh: Mesh) -> MeshInstance3D:
 var n := MeshInstance3D.new()
 n.name = label
 n.mesh = mesh
 n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 where.add_child(n)
 return n

func _paint(body: MeshInstance3D, model: String, role: String, paint: String, rgb: String) -> bool:
 for slot in body.mesh.get_surface_count():
  var m := body.mesh.surface_get_material(slot) as BaseMaterial3D
  if m != null and m.resource_name == "Paint":
   var key := model + "/" + role + "/" + paint + "/" + rgb
   if not _paint_cache.has(key):
    var replacement := m.duplicate() as BaseMaterial3D
    replacement.albedo_color = Color(rgb)
    _paint_cache[key] = replacement
   body.set_surface_override_material(slot,_paint_cache[key])
   return true
 return false

func attach(car: RigidBody3D, row: Dictionary) -> Dictionary:
 var model: String = row.model_key
 var paint: String = row.paint
 var rgb: String = row.paint_rgb_hex
 if not models.has(model) or paint.is_empty() or not Color.html_is_valid(rgb):
  return {}
 if not warm(model):
  return {}
 var visual_root := Node3D.new()
 visual_root.name = "FleetVisual"
 visual_root.position = car.get_visual_datum_local_m()
 car.add_child(visual_root)
 var drive_seat: Array = models[model].seats.driver
 var seat := Marker3D.new()
 seat.name = "DetachedDriverSeat"
 seat.position = Vector3(float(drive_seat[0]),float(drive_seat[1]),float(drive_seat[2]))
 visual_root.add_child(seat)
 var near_body := _mesh_child(visual_root,"NearBody",_mesh(model,"body_near"))
 var far_body := _mesh_child(visual_root,"FarBody",_mesh(model,"body_far"))
 var cabin := _mesh_child(visual_root,"Interior",_mesh(model,"interior_near"))
 if not _paint(near_body,model,"body_near",paint,rgb) or not _paint(far_body,model,"body_far",paint,rgb):
  return {}
 var near: Array[GeometryInstance3D] = [near_body,cabin]
 var far: Array[GeometryInstance3D] = [far_body]
 var hubs: Array[Node3D] = []
 var rolls: Array[Node3D] = []
 var wheel_mass_datum: PackedVector3Array = car.get_wheel_mounts_local_m()
 var radius: float = car.get_vehicle_spec().radius
 var unladen_radius: float = models[model].dimensions_m.tire_outer_radius
 if unladen_radius<=0.0 or absf(radius-unladen_radius)>.022:
  return {}
 var loaded_visual_scale:=radius/unladen_radius
 for i in 4:
  var hub := Node3D.new()
  hub.name = WHEELS[i]
  hub.position = wheel_mass_datum[i]
  hub.position.y = radius-car.get_spawn_origin_height_m()
  car.add_child(hub)
  var roll := Node3D.new()
  roll.name = "Roll"
  hub.add_child(roll)
  hubs.append(hub)
  rolls.append(roll)
  var n:=_mesh_child(roll,"NearWheel",_mesh(model,"wheel_near"))
  var f:=_mesh_child(roll,"FarWheel",_mesh(model,"wheel_far"))
  # Age/trim nominal tyre meshes are unladen dimensions. Fit the visible Y/Z
  # footprint to the calibrated shared loaded-contact radius without lifting hubs.
  n.scale=Vector3(1.0,loaded_visual_scale,loaded_visual_scale)
  f.scale=n.scale
  near.append(n)
  far.append(f)
 for n in far:
  n.hide()
 return {"near":near,"far":far,"hubs":hubs,"rolls":rolls,"seat":seat}

func set_far(parts: Dictionary, far: bool) -> void:
 for p: GeometryInstance3D in parts.near:
  p.visible = not far
 for p: GeometryInstance3D in parts.far:
  p.visible = far
