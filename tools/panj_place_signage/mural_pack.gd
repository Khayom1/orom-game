extends SceneTree
func _initialize()->void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2:quit(1);return
 var img:=Image.load_from_file(args[0]);img.generate_mipmaps()
 var tex:=PortableCompressedTexture2D.new();tex.set_keep_compressed_buffer(true)
 tex.create_from_image(img,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY,false,.94)
 var mat:=StandardMaterial3D.new();mat.resource_name="Panj school / caption plate"
 mat.albedo_texture=tex;mat.roughness=.79;mat.metallic_specular=.22
 mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
 var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES);s.set_material(mat)
 # UV interpolation on the actual near school enamel: underlying caption
 # X [-.42370,.41904], Y [1.39073,1.53130], wall surface local Z -3.611079.
 # Four millimetres proud and 8mm wider to fully cover old writing.
 for uv:Vector2 in [Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,0),Vector2(1,1),Vector2(0,1)]:
  s.set_uv(uv);s.set_normal(Vector3.BACK);s.add_vertex(Vector3(lerpf(-.430,.425,uv.x),lerpf(1.535,1.387,uv.y),-3.606))
 s.index();var m:=s.commit();m.resource_name="Caption on classroom mural • Тоҷикистон"
 var err:=ResourceSaver.save(m,args[1],ResourceSaver.FLAG_COMPRESS);print("MURAL_PACK ",err);quit(err)
