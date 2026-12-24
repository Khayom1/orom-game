extends SceneTree
func _initialize():
 var base="res://assets/yozgand_real/anatomical_trees/"
 var atlas:=load(base+"civic_far_atlas.res") as Texture2D
 var image:=atlas.get_image();var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array();var uv2:=PackedVector2Array();var tint:=PackedColorArray();var ix:=PackedInt32Array()
 var size=8.5
 for axis in 2:
  var frame:=image.get_region(Rect2i(0,axis*256,256,256));var bounds:=frame.get_used_rect().grow(2).intersection(Rect2i(0,0,256,256))
  var e:=Vector3.RIGHT if axis==0 else Vector3.FORWARD
  var dir:=Vector3.BACK if axis==0 else Vector3.RIGHT
  for y0 in range(bounds.position.y,bounds.end.y,8):
   var y1:=mini(y0+8,bounds.end.y)
   var lo:=256;var hi:=0
   for y in range(maxi(0,y0-2),mini(256,y1+2)):
    for x in range(bounds.position.x,bounds.end.x):
     if frame.get_pixel(x,y).a>.001:lo=mini(lo,x);hi=maxi(hi,x+1)
   if lo>=hi:continue
   lo=maxi(bounds.position.x,lo-2);hi=mini(bounds.end.x,hi+2)
   var ids:=[Vector2(lo,y1),Vector2(lo,y0),Vector2(hi,y0),Vector2(lo,y1),Vector2(hi,y0),Vector2(hi,y1)]
   for p:Vector2 in ids:
    ix.append(v.size());v.append(e*((p.x/256.-.5)*size)+Vector3.UP*((1.-p.y/256.)*size-.20))
    n.append((Vector3.UP*.78+dir*.39+e*((p.x-bounds.position.x)/float(bounds.size.x)-.5)*.64).normalized())
    uv.append((Vector2(0,axis*256)+p)/Vector2(256.,512.));uv2.append(Vector2(1.,0.));tint.append(Color.WHITE)
 var a:Array=[];a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2;a[Mesh.ARRAY_COLOR]=tint;a[Mesh.ARRAY_INDEX]=ix
 var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 print("CIVIC FAR ALPHA CONTOUR TRIS ",ix.size()/3)
 quit(ResourceSaver.save(m,base+"civic_far.res",ResourceSaver.FLAG_COMPRESS))
