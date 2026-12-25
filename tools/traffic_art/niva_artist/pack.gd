extends SceneTree
const DIR="res://assets/traffic_fleet/"
func _initialize():
 var a:=OS.get_cmdline_user_args()
 if a.size()!=2:quit(2);return
 var output:=a[0]
 for tag:String in ["base","orm","normal"]:
  if a[1]=="reuse" and ResourceLoader.exists(DIR+"niva_artist_"+tag+".res"):continue
  var im:=Image.new()
  if im.load(output+"/"+tag+".png")!=OK or im.generate_mipmaps(tag=="normal")!=OK:quit(3);return
  var tex:=PortableCompressedTexture2D.new();tex.resource_name="Niva original artist "+tag;tex.keep_compressed_buffer=true
  tex.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_BASIS_UNIVERSAL,tag=="normal")
  if ResourceSaver.save(tex,DIR+"niva_artist_"+tag+".res",ResourceSaver.FLAG_COMPRESS)!=OK:quit(4);return
 var base:=load(DIR+"niva_artist_base.res") as Texture2D
 var orm:=load(DIR+"niva_artist_orm.res") as Texture2D
 var normal:=load(DIR+"niva_artist_normal.res") as Texture2D
 for lod:String in ["near","far"]:
  var doc:=GLTFDocument.new();var st:=GLTFState.new()
  if doc.append_from_file(output+"/niva_"+lod+".glb",st)!=OK:quit(5);return
  var root:=doc.generate_scene(st)
  var triangles:=0
  for n:MeshInstance3D in root.find_children("*","MeshInstance3D",true,false):
   for i in n.mesh.get_surface_count():
    var mat:=n.mesh.surface_get_material(i) as StandardMaterial3D
    if mat.resource_name=="Niva_Artist_Atlas":
     mat.albedo_texture=base;mat.roughness_texture=orm;mat.roughness_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_GREEN;mat.roughness=1.;mat.metallic_texture=orm;mat.metallic_texture_channel=BaseMaterial3D.TEXTURE_CHANNEL_BLUE;mat.metallic=1.
     mat.normal_enabled=lod=="near";mat.normal_texture=normal if lod=="near" else null
     mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
     mat.texture_repeat=false
    elif "Glazing" in mat.resource_name:
     mat.metallic=0.;mat.cull_mode=BaseMaterial3D.CULL_DISABLED;mat.roughness=.19
     if lod=="near":mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;mat.albedo_color=Color(.115,.18,.21,.24)
    triangles+=int(n.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX].size()/3)
  for w in ["WheelFL","WheelFR","WheelRL","WheelRR"]:
   if root.find_child(w,true,false)==null:quit(6);return
  var pack:=PackedScene.new()
  if pack.pack(root)!=OK or ResourceSaver.save(pack,DIR+"lada_niva_"+lod+".scn",ResourceSaver.FLAG_COMPRESS)!=OK:quit(7);return
  root.free()
  print("NIVA_PACK ",lod," triangles=",triangles)
 quit()
