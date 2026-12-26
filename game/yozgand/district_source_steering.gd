extends RefCounted
## Isolate only the original connected steering assemblies, not dashboards,
## column stalks or painted substitutes. The exact expected counts and
## source-local bounds are fail-closed; no edited external assets required.
# Profile: mesh name, centre, axis, exact inclusive triangle ranges per
# original surface, expected triangle count, max local bounding extent.
const SPECS:Dictionary={
 "toyota_corolla_s_2012":["CorollaCabin",Vector3(-.36197,.86285,-.28908),Vector3(0,.3513,.9362),{4:[[137,142]],6:[[1463,1550]],7:[[278,633]],10:[[400,479]],13:[[0,722]],14:[[0,37]]},1291,Vector3(.22,.21,.12)],
 "daewoo_nexia":["Body",Vector3(-.41119,.78406,-.41589),Vector3(0,.40655,.91363),{0:[[15208,15403]]},196,Vector3(.203,.193,.114)],
 "lada_niva_4x4":["Coachwork_Mesh",Vector3(-.37207,.95706,-.24014),Vector3(0,.36676,.93031),{0:[[548,657],[2475,2518]]},154,Vector3(.201,.191,.105)],
 "mercedes_c_class_w202":["Body",Vector3(-.37502,.77699,-.46004),Vector3(0,-.41983,.9076),{1:[[3584,3883]]},300,Vector3(.204,.183,.104)],
 "mercedes_sprinter":["Body",Vector3(-.45001,1.33998,-1.43004),Vector3(0,-.49018,.87162),{0:[[9446,9865]]},420,Vector3(.219,.195,.133)],
 "uaz_452":["Coachwork_Trim_near",Vector3(-.41084,1.36770,-1.41083),Vector3(0,.88515,.46530),{0:[[6546,6546],[6555,6601],[6605,6645]]},89,Vector3(.178,.115,.181)],
 "izh_2715":["Coachwork_mesh",Vector3(-.28802,.91380,-.44955),Vector3(0,.57252,.81989),{0:[[8460,8842]]},383,Vector3(.214,.185,.148)],
}
const HASHES:Dictionary={
 "toyota_corolla_s_2012":"685e69c61de6c422607a79db6fab29a5e963dc7e54fa25d3178296e717f676e4",
 "daewoo_nexia":"633c7aa07ed3a724574e98065ec2883c0798471aceeb1bb5e85950facd100895",
 "lada_niva_4x4":"c8238d020302a1de1b93050fb81bb9146a1106c212ea6dbc2bb418cd0b60705b",
 "mercedes_c_class_w202":"a5dd4413ea56f1e48e344de6a41bda9ccb6cfbe7f5e627690208914003100c76",
 "mercedes_sprinter":"394cfad75ed7280a426e7be642b149c850ac33d215d7e9df63b11ebed27e3bd9",
 "uaz_452":"eca459e7a4b8c66601ce4469404bf22eeba59b492c3b0ca8886d505ed00808e4",
 "izh_2715":"edb8143937ee0eec0be5d61a2cb99368ca6556f64918a634d536ee5c08e22730",
}
const NAME:=&"OriginalSteeringPivot"
static func _inside(v:Vector3,c:Vector3,e:Vector3)->bool:
 var d:Vector3=(v-c).abs()
 return d.x<=e.x and d.y<=e.y and d.z<=e.z
static func _indices(a:Array)->PackedInt32Array:
 if a[Mesh.ARRAY_INDEX]!=null and not a[Mesh.ARRAY_INDEX].is_empty():return a[Mesh.ARRAY_INDEX]
 var ids:=PackedInt32Array();ids.resize(a[Mesh.ARRAY_VERTEX].size())
 for i in ids.size():ids[i]=i
 return ids
# Compact both subsets by original index. Every attribute, including UV,
# tangent and color, is copied without inventing values or duplicating the
# full body vertex buffer merely to draw a few steering triangles.
static func _compact(a:Array,ids:PackedInt32Array)->Array:
 var n:int=a[Mesh.ARRAY_VERTEX].size()
 var order:=PackedInt32Array();var mapped:=PackedInt32Array();var remap:Dictionary={}
 for id in ids:
  if id<0 or id>=n:return []
  if not remap.has(id):
   remap[id]=order.size();order.append(id)
  mapped.append(remap[id])
 var out:Array=[];out.resize(Mesh.ARRAY_MAX)
 for i in Mesh.ARRAY_INDEX:
  if a[i]==null or a[i].is_empty():continue
  if n<=0 or a[i].size()%n!=0:return []
  var stride:int=int(a[i].size()/n)
  var b:Variant=a[i].duplicate();b.resize(0)
  for old in order:
   for k in stride:b.append(a[i][old*stride+k])
  out[i]=b
 out[Mesh.ARRAY_INDEX]=mapped
 return out

static func _append(mesh:ArrayMesh,old:Mesh,slot:int,arrays:Array,ids:PackedInt32Array)->bool:
 if ids.is_empty():return true
 var data:=_compact(arrays,ids)
 if data.is_empty():return false
 var before:=mesh.get_surface_count()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
 if mesh.get_surface_count()!=before+1:return false
 mesh.surface_set_material(before,old.surface_get_material(slot))
 mesh.surface_set_name(before,old.surface_get_name(slot))
 return true

static func split(model:String,source:Mesh)->Dictionary:
 if not SPECS.has(model) or not source is ArrayMesh or source.get_blend_shape_count()!=0:return {}
 var spec:Array=SPECS[model];var c:Vector3=spec[1];var axis:Vector3=spec[2];var spans:Dictionary=spec[3];var extent:Vector3=spec[5]
 var body:=ArrayMesh.new();var wheel:=ArrayMesh.new();var total:=0;var count:=0
 for slot in source.get_surface_count():
  if source.surface_get_primitive_type(slot)!=Mesh.PRIMITIVE_TRIANGLES:return {}
  var a:=source.surface_get_arrays(slot);var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:=_indices(a)
  if ids.size()%3!=0:return {}
  for col in range(Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_INDEX):
   if a[col]!=null and not a[col].is_empty():return {}
  var keep:=PackedInt32Array();var take:=PackedInt32Array()
  var ranges:Array=spans.get(slot,[])
  for pair:Array in ranges:
   if pair[0]<0 or pair[1]<pair[0] or (pair[1]+1)*3>ids.size():return {}
  total+=int(ids.size()/3)
  for j in range(0,ids.size(),3):
   var chosen:=false
   for pair:Array in ranges:
    if int(j/3)>=pair[0] and int(j/3)<=pair[1]:
     chosen=true;break
   if chosen:count+=1
   for k in 3:
    if chosen:
     if not _inside(v[ids[j+k]],c,extent):return {}
     take.append(ids[j+k])
    else:keep.append(ids[j+k])
  if not _append(body,source,slot,a,keep) or not _append(wheel,source,slot,a,take):return {}
 if count!=spec[4] or wheel.get_surface_count()==0:return {}
 return {"body":body,"wheel":wheel,"center":c,"axis":axis.normalized(),"count":count,"total":total}

static func prepare(root:Node3D,model:String,cache:Dictionary,verified_sha:String)->bool:
 if not SPECS.has(model) or verified_sha!=HASHES[model]:return false
 var mesh:=root.find_child(String(SPECS[model][0]),true,false) as MeshInstance3D
 if mesh==null or mesh.mesh==null:return false
 if not cache.has(model):
  var data:=split(model,mesh.mesh)
  if data.is_empty():return false
  cache[model]=data
 var d:Dictionary=cache[model]
 mesh.mesh=d.body
 var pivot:=Node3D.new();pivot.name=NAME;pivot.position=d.center;pivot.set_meta("axis",d.axis);pivot.set_meta("source_triangle_count",d.count)
 mesh.add_child(pivot);pivot.owner=root
 var art:=MeshInstance3D.new();art.name="OriginalSteeringAssembly";art.mesh=d.wheel;art.position=-d.center
 art.cast_shadow=mesh.cast_shadow;art.material_override=mesh.material_override
 pivot.add_child(art);art.owner=root
 return true

# The supplied VAZ shell has no wheel at the validated driver grip.
# A new compact, original VAZ-style assembly is registered at the measured
# grip datum. Its geometry is independent of the immutable static shell.
const VAZ_ART:="res://assets/traffic_fleet/vaz_2107_steering.glb"
static func attach_vaz(root:Node3D,parts:Dictionary)->bool:
 var packed:=load(VAZ_ART) as PackedScene
 if packed==null:return false
 var visual:=packed.instantiate() as Node3D
 if visual==null:return false
 var pivot:=Node3D.new()
 pivot.name=NAME
 var rural=preload("res://game/yozgand/district_rural_player.gd")
 pivot.position=Vector3(-.349,.875,-.356+float(rural.PROFILES["vaz_2107"].mid_z))
 var axis:=Vector3(0.,sin(.35),cos(.35))
 pivot.set_meta("axis",axis)
 root.add_child(pivot)
 visual.name="AuthoredVAZSteeringAssembly";visual.basis=Basis(Vector3.RIGHT,-.35)
 pivot.add_child(visual)
 for m:MeshInstance3D in visual.find_children("*","MeshInstance3D",true,false):
  m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 parts["source_steering"]=pivot
 return true

static func bind(parts:Dictionary,root:Node3D)->void:
 var pivot:=root.find_child(String(NAME),true,false) as Node3D
 if pivot!=null:parts["source_steering"]=pivot

static func update(parts:Dictionary,steering:float)->void:
 var pivot:Node3D=parts.get("source_steering")
 if not is_instance_valid(pivot) or not is_finite(steering):return
 var axis:Vector3=pivot.get_meta("axis",Vector3.BACK)
 pivot.basis=Basis(axis,-steering*15.)
