extends RefCounted
## Two small paint-only door markings. Clip the source enamel triangles to a
## measured rectangle below the handle; no floating slab, decal renderer,
## new shadow, or per-frame surface search.
const Y_MIN:=.54
const Y_MAX:=.68
const Z_MIN:=-.65
const Z_MAX:=-.02
const PANJ:=preload("res://assets/traffic_fleet/taxi_panj.svg")
const YOZGAND:=preload("res://assets/traffic_fleet/taxi_yozgand.svg")
static var _mesh_cache:Dictionary={}
static var _materials:Dictionary={}

static func _clip(poly:Array[Vector3],axis:int,edge:float,above:bool)->Array[Vector3]:
 var out:Array[Vector3]=[]
 if poly.is_empty():return out
 var a:Vector3=poly.back()
 var inside:bool=a[axis]>=edge if above else a[axis]<=edge
 for b:Vector3 in poly:
  var next:bool=b[axis]>=edge if above else b[axis]<=edge
  if next!=inside:
   out.append(a.lerp(b,(edge-a[axis])/(b[axis]-a[axis])))
  if next:out.append(b)
  a=b;inside=next
 return out

static func _mesh(shell:Node3D,skin:Node3D,near:bool)->ArrayMesh:
 var key:="near" if near else "far"
 if _mesh_cache.has(key):return _mesh_cache[key]
 var surface:=SurfaceTool.new();surface.begin(Mesh.PRIMITIVE_TRIANGLES)
 var count:=0
 for part:MeshInstance3D in shell.find_children("*","MeshInstance3D",true,false):
  if part.mesh==null:continue
  if near and part.name not in [&"DoorFLTrim",&"DoorFRTrim"]:continue
  var to_skin:=skin.global_transform.affine_inverse()*part.global_transform
  for idx:int in part.mesh.get_surface_count():
   var material:=part.mesh.surface_get_material(idx)
   if material==null or material.resource_name!="Enamel":continue
   var arrays:=part.mesh.surface_get_arrays(idx)
   var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
   var indices:PackedInt32Array=arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX]!=null else PackedInt32Array()
   if indices.is_empty():
    for i in v.size():indices.append(i)
   for i in range(0,indices.size()-2,3):
    var a:Vector3=to_skin*v[indices[i]]
    var b:Vector3=to_skin*v[indices[i+1]]
    var c:Vector3=to_skin*v[indices[i+2]]
    var n:Vector3=(b-a).cross(c-a).normalized()
    var mid:Vector3=(a+b+c)/3.
    if absf(n.x)<.65 or absf(mid.x)<.70:continue
    if signf(mid.x)!=signf(n.x):n=-n
    var poly:Array[Vector3]=[a,b,c]
    poly=_clip(poly,1,Y_MIN,true);poly=_clip(poly,1,Y_MAX,false)
    poly=_clip(poly,2,Z_MIN,true);poly=_clip(poly,2,Z_MAX,false)
    if poly.size()<3:continue
    for j in range(1,poly.size()-1):
     var tri:Array[Vector3]=[poly[0],poly[j],poly[j+1]]
     if (tri[1]-tri[0]).cross(tri[2]-tri[0]).length_squared()<.00000000001:continue
     for p:Vector3 in tri:
      var u:float=(p.z-Z_MIN)/(Z_MAX-Z_MIN)
      surface.set_uv(Vector2(1.-u if mid.x>0. else u,1.-(p.y-Y_MIN)/(Y_MAX-Y_MIN)))
      surface.set_normal(n)
      surface.add_vertex(p+n*.0012)
     count+=1
 if count==0:return null
 var mesh:=surface.commit()
 _mesh_cache[key]=mesh
 return mesh

static func mount(shell:Node3D,skin:Node3D,near:bool,destination:String)->MeshInstance3D:
 var mesh:=_mesh(shell,skin,near)
 if mesh==null:return null
 var marking:=MeshInstance3D.new();marking.name="TaxiDoorVinyl"
 marking.mesh=mesh;marking.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 marking.visibility_range_end=32.
 skin.add_child(marking)
 set_destination(marking,destination)
 return marking

static func set_destination(marking:MeshInstance3D,destination:String)->void:
 if not is_instance_valid(marking):return
 if not _materials.has(destination):
  var m:=StandardMaterial3D.new()
  m.albedo_texture=PANJ if destination=="Панҷ" else YOZGAND
  m.roughness=.62;m.metallic=0.;m.cull_mode=BaseMaterial3D.CULL_DISABLED
  _materials[destination]=m
 marking.material_override=_materials[destination]
 marking.set_meta("destination",destination)
