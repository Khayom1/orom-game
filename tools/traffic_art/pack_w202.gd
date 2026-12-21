extends SceneTree
# Standalone GLBs contain all geometry, colours and four local PBR materials.
func _initialize() -> void:
 var args = OS.get_cmdline_user_args()
 if args.size() != 2:
  quit(2)
  return
 var doc := GLTFDocument.new()
 var st := GLTFState.new()
 var err := doc.append_from_file(args[0], st)
 if err != OK:
  push_error("Cannot import original traffic mesh")
  quit(err)
  return
 var scene := doc.generate_scene(st)
 var pack := PackedScene.new()
 err = pack.pack(scene)
 if err == OK:
  err = ResourceSaver.save(pack, args[1], ResourceSaver.FLAG_COMPRESS | ResourceSaver.FLAG_BUNDLE_RESOURCES)
 if err == OK:
  var test = ResourceLoader.load(args[1], "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
  if test == null:
   err = ERR_CANT_OPEN
  else:
   var inst = test.instantiate()
   for wheel in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
    if inst.find_child(wheel,true,false) == null:
     push_error("Missing " + wheel)
     err = ERR_INVALID_DATA
   inst.free()
 scene.free()
 quit(err)
