extends SceneTree
const BASE="res://assets/yozgand_real/anatomical_trees/"
const NAMES=["west_shelter","west_orchard"]
const SIZES=[12.2,8.6]
func _initialize():run.call_deferred()
func run():
 if DisplayServer.get_name()=="headless":quit(2);return
 var shader:=Shader.new()
 shader.code="""shader_type spatial;
 render_mode unshaded,cull_disabled;
 uniform sampler2D photo:source_color,filter_linear_mipmap,repeat_disable;
 void fragment(){vec4 px=texture(photo,UV);vec3 c=OUTPUT_IS_SRGB?COLOR.rgb:pow(max(COLOR.rgb,vec3(.0001)),vec3(2.2));ALBEDO=px.rgb*c;ALPHA=px.a;ALPHA_SCISSOR_THRESHOLD=.28;}
 """
 var mat:=ShaderMaterial.new();mat.shader=shader
 var image:=Image.load_from_file(ProjectSettings.globalize_path(BASE+"tree_texture.png"));image.generate_mipmaps()
 mat.set_shader_parameter("photo",ImageTexture.create_from_image(image))
 var v:=SubViewport.new()
 v.size=Vector2i(256,256);v.own_world_3d=true;v.transparent_bg=true;v.render_target_update_mode=SubViewport.UPDATE_DISABLED
 root.add_child(v)
 var node:=MeshInstance3D.new();v.add_child(node);node.material_override=mat
 var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.near=.1;cam.far=50.
 v.add_child(cam);cam.make_current()
 var atlas:=Image.create(512,512,false,Image.FORMAT_RGBA8);atlas.fill(Color(0,0,0,0))
 for k in 2:
  node.mesh=load(BASE+NAMES[k]+"_mid.res")
  cam.size=SIZES[k]
  var verts:=PackedVector3Array();var norms:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array();var col:=PackedColorArray()
  for a in 2:
   var center:Vector3=Vector3.UP*(float(SIZES[k])*.5-.20);var dir:=Vector3.BACK if a==0 else Vector3.RIGHT
   cam.position=center+dir*18.;cam.look_at(center)
   for i in 3:
    v.render_target_update_mode=SubViewport.UPDATE_ONCE;await process_frame;RenderingServer.force_draw(false);await process_frame
   var frame:=v.get_texture().get_image();frame.convert(Image.FORMAT_RGBA8)
   atlas.blit_rect(frame,Rect2i(0,0,256,256),Vector2i(k*256,a*256))
   var box:=frame.get_used_rect().grow(2).intersection(Rect2i(0,0,256,256))
   if box.size.x<5 or box.size.y<5:printerr("EMPTY FAR ",NAMES[k]);quit(2);return
   var base:=Vector2(k*256,a*256)
   var e:=cam.global_basis.x
   var l:=float(box.position.x);var r:=float(box.end.x);var top:=float(box.position.y);var bottom:=float(box.end.y)
   for px:Vector2 in [Vector2(l,bottom),Vector2(l,top),Vector2(r,top),Vector2(l,bottom),Vector2(r,top),Vector2(r,bottom)]:
    verts.append(e*((px.x/256.-.5)*SIZES[k])+Vector3.UP*((1.-px.y/256.)*SIZES[k]-.20))
    norms.append((Vector3.UP*.78+dir*.39+e*((px.x-l)/(r-l)-.5)*.64).normalized())
    uv.append((base+px)/Vector2(512.,512.));uv2.append(Vector2(1.,0.));col.append(Color.WHITE)
   print("BAKED SOURCE ",NAMES[k]," ",a," ",box)
  var ar:Array=[];ar.resize(Mesh.ARRAY_MAX);ar[Mesh.ARRAY_VERTEX]=verts;ar[Mesh.ARRAY_NORMAL]=norms;ar[Mesh.ARRAY_TEX_UV]=uv;ar[Mesh.ARRAY_TEX_UV2]=uv2;ar[Mesh.ARRAY_COLOR]=col
  var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
  if ResourceSaver.save(mesh,BASE+NAMES[k]+"_far.res",ResourceSaver.FLAG_COMPRESS)!=OK:quit(3);return
 atlas.fix_alpha_edges();atlas.save_png(OS.get_environment("TREE39_OUT").path_join("west_far_atlas_preview.png"));atlas.generate_mipmaps()
 var tex:=PortableCompressedTexture2D.new();tex.keep_compressed_buffer=true
 tex.create_from_image(atlas,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
 print("PORTRAIT_RESOURCE ",ResourceSaver.save(tex,BASE+"west_far_atlas.res",ResourceSaver.FLAG_COMPRESS)," size=",tex.get_size())
 v.queue_free();await process_frame;quit()
