extends SceneTree
# Build a self-contained Godot mesh with its mipmapped original fascia.
# Replaces the full visible face on the same three existing sign panels.
func _initialize()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2:quit(1);return
 var im:=Image.load_from_file(args[0])
 if im==null or im.is_empty():quit(2);return
 im.convert(Image.FORMAT_RGB8);im.generate_mipmaps()
 var t:=PortableCompressedTexture2D.new();t.set_keep_compressed_buffer(true)
 t.create_from_image(im,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.93)
 var mat:=StandardMaterial3D.new();mat.resource_name="Dull screen-printed enamel · Панҷ"
 mat.albedo_texture=t;mat.roughness=.75;mat.metallic=.02;mat.metallic_specular=.24
 mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES);s.set_material(mat)
 for p in [[3.04,-6.63,4.93,.872,-1.],[3.963,6.734,4.816,.783,1.],[3.963,5.93,4.816,.783,-1.]]:
  # Mounted on the sign, not on open space. 12 mm reveal prevents distant coplanar flicker.
  var side:=float(p[4]);var normal:=Vector3.BACK*side
  for uv:Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
   s.set_normal(normal);s.set_uv(uv)
   s.add_vertex(Vector3((uv.x-.5)*float(p[2])*side,float(p[0])+(.5-uv.y)*float(p[3]),float(p[1])+side*.012))
 s.index();var mesh:=s.commit();mesh.resource_name="Panj market • three original enamel faces"
 var e:=ResourceSaver.save(mesh,args[1],ResourceSaver.FLAG_COMPRESS)
 print("SAVED ",e," ",args[1]);quit(0 if e==OK else 3)
