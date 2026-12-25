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
 # Store the atlas once with all mip levels and GPU-transcodable compression.
 # Only the transparent cab uses blending. Disable face cull on the glass only.
 var cache:Dictionary={}
 for ob:MeshInstance3D in scene.find_children("*","MeshInstance3D",true,false):
  for surface in ob.mesh.get_surface_count():
   var m=ob.mesh.surface_get_material(surface) as StandardMaterial3D
   if not m:continue
   if m.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED:
    m.cull_mode=BaseMaterial3D.CULL_DISABLED
    m.metallic=0.
    m.roughness=.13
    continue
   for prop:StringName in [&"albedo_texture",&"normal_texture",&"roughness_texture",&"metallic_texture"]:
    var tex=m.get(prop) as Texture2D
    if not tex or tex is PortableCompressedTexture2D:continue
    if not cache.has(tex):
     var img=tex.get_image()
     if img==null or img.is_empty():push_error("Missing original PBR texture");quit(3);return
     if img.is_compressed():img.decompress()
     img.generate_mipmaps(prop==&"normal_texture")
     var portable:=PortableCompressedTexture2D.new()
     portable.keep_compressed_buffer=true
     portable.create_from_image(img,PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL,prop==&"normal_texture")
     cache[tex]=portable
    m.set(prop,cache[tex])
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
