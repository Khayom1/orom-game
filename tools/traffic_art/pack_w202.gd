extends SceneTree
# Standalone GLBs contain all geometry, colours and four local PBR materials.
func _initialize() -> void:
 var args = OS.get_cmdline_user_args()
 if args.size() != 3:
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
 # Replace the embedded interchange texture with one portable shared resource.
 # The user must pack this pair inside the actual project or a small staging
 # project with the same assets/traffic_fleet layout. Never reuse an older bake.
 var image:=Image.new()
 if image.load(args[2])!=OK or image.generate_mipmaps()!=OK:
  quit(3);return
 var atlas_path:="res://assets/traffic_fleet/w202_optics.res"
 var shared:=ImageTexture.create_from_image(image)
 shared.resource_name="W202 Esprit headlamp and grille"
 if ResourceSaver.save(shared,atlas_path,ResourceSaver.FLAG_COMPRESS)!=OK:
  quit(4);return
 var material_found:=false
 for mesh:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
  for i in mesh.mesh.get_surface_count():
   var material:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
   if material!=null and material.resource_name=="Trim":
    material.albedo_texture=load(atlas_path);material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    material.texture_repeat=false;material_found=true
 if not material_found:quit(5);return
 var pack := PackedScene.new()
 err = pack.pack(scene)
 if err == OK:
  err = ResourceSaver.save(pack, args[1], ResourceSaver.FLAG_COMPRESS)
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
