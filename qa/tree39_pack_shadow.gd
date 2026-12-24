extends SceneTree
const BASE="res://assets/yozgand_real/anatomical_trees/"
func _initialize():
 for name:String in ["poplar","willow","fruit","west_orchard"]:
  var high:=load(BASE+name+"_near.res") as ArrayMesh
  var a:=high.surface_get_arrays(0);var compact:Array=[];compact.resize(Mesh.ARRAY_MAX)
  for attr:int in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_TEX_UV2,Mesh.ARRAY_COLOR,Mesh.ARRAY_INDEX]:compact[attr]=a[attr].slice(0,1204*3)
  var proxy:=ArrayMesh.new();proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,compact)
  # Actual tree photo silhouette is rendered only into shadow maps. The source
  # bark remains actual exact 3D geometry in the first surface.
  var v:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array()
  for s in 3:
   for p:Vector2 in [Vector2(0,1),Vector2(0,0),Vector2(1,0),Vector2(0,1),Vector2(1,0),Vector2(1,1)]:
    v.append(Vector3(p.x,p.y,float(s)));uv.append(p);uv2.append(Vector2(s,0))
  var planes:Array=[];planes.resize(Mesh.ARRAY_MAX);planes[Mesh.ARRAY_VERTEX]=v;planes[Mesh.ARRAY_TEX_UV]=uv;planes[Mesh.ARRAY_TEX_UV2]=uv2
  proxy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,planes)
  var png:=Image.load_from_file(ProjectSettings.globalize_path(BASE+name+"_shadow.png"));png.convert(Image.FORMAT_L8);png.generate_mipmaps()
  var mask:=PortableCompressedTexture2D.new();mask.keep_compressed_buffer=true
  mask.create_from_image(png,PortableCompressedTexture2D.COMPRESSION_MODE_LOSSLESS)
  var e1:=ResourceSaver.save(proxy,BASE+name+"_shadow_proxy.res",ResourceSaver.FLAG_COMPRESS)
  var e2:=ResourceSaver.save(mask,BASE+name+"_shadow_mask.res",ResourceSaver.FLAG_COMPRESS)
  print("SHADOW_PACK ",name," exact bark=",proxy.surface_get_array_index_len(0)/3," projected=",proxy.surface_get_array_len(1)/3," mask image=",mask.get_size()," format=",mask.get_image().get_format()," errors=",e1,"/",e2)
  if e1!=OK or e2!=OK:quit(1);return
 quit()
