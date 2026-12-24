extends SceneTree
const MAT=preload("res://assets/vegetation_photographic/grass_photo.tres")
func _initialize()->void:
 var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("GRASS_BAKE_JSON")))
 var bounds:Dictionary=load("res://tools/vegetation_photographic/portrait_bounds.json").data
 var specs=[["small_b",.36,"meadow_grass"],["small_b",.66,"verge_grass"],["tall_c",.62,"seed_grass"],["tall_a",.49,"cut_grass"]]
 for row in specs.size():
  var spec:Array=specs[row];var k:String=spec[0];var name:String=spec[2];var d:Dictionary=data["grass_medium_01_"+k+"_LOD0"]
  var lo:=Vector3.INF;var hi:=-Vector3.INF
  for r in d.v:
   var p:=Vector3(r[0],r[1],r[2]);lo=lo.min(p);hi=hi.max(p)
  var s:float=float(spec[1])/(hi.y-lo.y)
  var v:=PackedVector3Array();var n:=PackedVector3Array();var uv:=PackedVector2Array()
  for r in d.v:v.append((Vector3(r[0],r[1],r[2])-Vector3((lo.x+hi.x)*.5,lo.y,(lo.z+hi.z)*.5))*s)
  for r in d.n:n.append(Vector3(r[0],r[1],r[2]).normalized())
  for r in d.uv:uv.append(Vector2(r[0],r[1]))
  var a:Array=[];a.resize(Mesh.ARRAY_MAX);a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_INDEX]=PackedInt32Array(d.i)
  var m:=ImporterMesh.new();m.add_surface(Mesh.PRIMITIVE_TRIANGLES,a);m.generate_lods(45.,45.,[])
  var lods:Dictionary={};var counts:Array=[]
  if m.get_surface_lod_count(0)>0:
   var ix:=m.get_surface_lod_indices(0,0);lods[.006]=ix;counts.append([.006,ix.size()/3])
  a=m.get_surface_arrays(0);v=a[Mesh.ARRAY_VERTEX];n=a[Mesh.ARRAY_NORMAL];uv=a[Mesh.ARRAY_TEX_UV]
  var uv2:=PackedVector2Array();uv2.resize(v.size())
  var portrait:=PackedInt32Array();var rec:Dictionary=bounds[name];var side:float=rec.side;var center:float=rec.center
  for axis in 2:
   var b:Array=rec.axes[axis];var across:=Vector3.LEFT if axis==0 else Vector3.FORWARD
   var facing:=Vector3.FORWARD if axis==0 else Vector3.RIGHT
   var start:=v.size()
   for px in [Vector2(b[0],b[3]),Vector2(b[0],b[1]),Vector2(b[2],b[1]),Vector2(b[2],b[3])]:
    v.append(across*((px.x/512.-.5)*side)+Vector3.UP*(center+(0.5-px.y/512.)*side))
    n.append((facing*.36+Vector3.UP*.88).normalized())
    uv.append((Vector2(axis*256+6,row*256+6)+px*244./512.)/Vector2(512.,1024.))
    uv2.append(Vector2(1.,0.))
   portrait.append_array(PackedInt32Array([start,start+1,start+2,start,start+2,start+3]))
  lods[.018]=portrait;counts.append([.018,portrait.size()/3])
  a[Mesh.ARRAY_VERTEX]=v;a[Mesh.ARRAY_NORMAL]=n;a[Mesh.ARRAY_TEX_UV]=uv;a[Mesh.ARRAY_TEX_UV2]=uv2
  var mesh:=ArrayMesh.new();mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a,[],lods);mesh.surface_set_material(0,MAT);mesh.resource_name="Poly Haven grass medium 01 "+name
  print("GRASS_FINAL ",name," bounds=",mesh.get_aabb()," full=",d.i.size()/3," lods=",counts)
  assert(ResourceSaver.save(mesh,"res://assets/vegetation_photographic/"+name+".res")==OK)
 quit()
