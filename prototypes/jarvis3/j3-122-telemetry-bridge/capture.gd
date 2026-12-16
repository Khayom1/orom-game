extends SceneTree
## Synthetic flat-track pickup; wall case is an explicit no-sample control.
const Probe = preload("res://probe.gd")

func _initialize() -> void:
 call_deferred("_run")

func _box(at: Vector3, size: Vector3) -> void:
 var body := StaticBody3D.new()
 var node := CollisionShape3D.new()
 var box := BoxShape3D.new()
 box.size = size
 node.shape = box
 body.add_child(node)
 body.position = at
 body.set_meta("j3_surface", "asphalt")
 body.collision_layer = 1
 root.add_child(body)

func _run() -> void:
 var args := OS.get_cmdline_user_args()
 if args.size() != 1 or args[0] not in ["return", "wall"] or Engine.physics_ticks_per_second != Probe.HZ:
  quit(2)
  return
 _box(Vector3(0, -0.45, 0), Vector3(200, 0.9, 240))
 if args[0] == "wall":
  _box(Vector3(0, 1, -9), Vector3(20, 2, 1))
 var pickup := Probe.new()
 if not pickup.configure("farm_pickup"):
  quit(3)
  return
 pickup.position.y = 0.98
 root.add_child(pickup)
 for _n in range(Probe.WARMUP + Probe.INTERVALS + 10):
  await physics_frame
  if not pickup.failed.is_empty():
   push_error(pickup.failed)
   quit(4)
   return
  if pickup.rows.size() == Probe.INTERVALS + 1:
   var data := {"schema":"orom.j3.pickup-trace.v1", "case":args[0],
    "profile":"farm_pickup", "vehicle_id":"lr122:bridge-01", "sample_id":1,
    "engine":Engine.get_version_info().string, "hz":Engine.physics_ticks_per_second,
    "actual_tire_load":"UNKNOWN", "rows":pickup.rows}
   # Keep the trace out of the engine log, which can truncate long lines.
   var file := FileAccess.open("res://trace.json", FileAccess.WRITE)
   if file == null:
    quit(5)
    return
   file.store_line(JSON.stringify(data))
   file.close()
   quit(0)
   return
 quit(6)
