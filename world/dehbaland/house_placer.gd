extends Node3D
## Rural district streaming. These are invented game addresses, not real households.
## Near homes use their original native resources without altering family rooms or occupants.
const SITES=preload("res://world/dehbaland/house_sites.json")
const ROSTER:JSON=preload("res://game/people/roster.json")
# This is only a link to the People system's one roster. It never registers or spawns a second person.
var _members_by_address:Dictionary={}
func household_member_ids(address:int)->PackedStringArray:
 return PackedStringArray(_members_by_address.get(address,PackedStringArray()))
const NEAR_M:=150.0
const LEAVE_M:=182.0
const PHYS_IN_M:=60.0
const PHYS_OUT_M:=76.0
var land:Node3D
var active:Dictionary={}
var distant:Dictionary={}
const EXTERIOR_MESHES:Dictionary={141:["shell","yard"],142:["H06_ExteriorProxy"],143:["FarSilhouette"],144:["shell","yard"],145:["far"],146:["Far"]}
const H06_FAR=preload("res://assets/panj_housing/H06/far.glb")
var dormant:Dictionary={}
var bodies:Dictionary={}
var errors:Dictionary={}
var pending:Dictionary={}
var requested:Dictionary={}
var focus:=Vector2.INF
var peak:=0
var loads:=0
var drops:=0
var art:Material
static func pair(p:Array)->Vector2:return Vector2(float(p[0]),float(p[1]))
static func add_pads(target:Array)->void:
 for row:Dictionary in SITES.data.sites:
  # Local adaptation inside these six invented plots only. Feather is inside
  # the yard perimeter; neither street centre-lines nor original families move.
  target.append({"center":row.pad_center_xz,"size":[float(row.lot_size[0])-5.,float(row.lot_size[1])-5.],"yaw":deg_to_rad(float(row.yaw_deg)),"feather":1.8})
func setup(t:Node3D,shared_surface:Material)->void:
 land=t;art=shared_surface;set_process(false)
 for row:Dictionary in SITES.data.sites:_members_by_address[int(row.address)]=PackedStringArray()
 for person:Dictionary in ROSTER.data:
  var address:=int(person.address)
  if person.village!="debland" or not _members_by_address.has(address):continue
  # Use canonical ID; an overnight route change does not create another inhabitant.
  var residents:PackedStringArray=_members_by_address[address]
  residents.append(str(person.id));_members_by_address[address]=residents
 for row:Dictionary in SITES.data.sites:_install_distant(row)
# Keep the same authored distant silhouette (or exact exterior shell/yard).
# No rooms, collision shapes, callbacks, resident nodes or duplicated physics.
func _install_distant(row:Dictionary)->void:
 var id:=int(row.address)
 var packed:PackedScene=H06_FAR if id==142 else load(String(row.scene)) as PackedScene
 if packed==null:return
 var source:=packed.instantiate() as Node3D
 var exterior:=Node3D.new();exterior.name="DistantAddress%d"%id
 var p:=pair(row.origin_xz)
 exterior.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(float(row.yaw_deg))),Vector3(p.x,land.height_local(p.x,p.y),p.y))
 for mesh:MeshInstance3D in source.find_children("*","MeshInstance3D",true,false):
  if not String(mesh.name) in EXTERIOR_MESHES[id] or mesh.mesh==null:continue
  var part:=MeshInstance3D.new();part.name=mesh.name;part.mesh=mesh.mesh
  var local:=mesh.transform;var ancestor:Node=mesh.get_parent()
  while ancestor!=null and ancestor!=source:
   if ancestor is Node3D:local=(ancestor as Node3D).transform*local
   ancestor=ancestor.get_parent()
  part.transform=local
  part.cast_shadow=mesh.cast_shadow;part.material_override=mesh.material_override
  for k in mesh.get_surface_override_material_count():
   part.set_surface_override_material(k,mesh.get_surface_override_material(k))
  exterior.add_child(part)
 source.free()
 if exterior.get_child_count()==0:exterior.free();return
 preload("res://assets/yozgand_real/materials/native_house_plaster.gd").apply(exterior)
 preload("res://assets/yozgand_real/materials/regional_exterior_finish.gd").apply(exterior)
 add_child(exterior);distant[id]=exterior
func _outside_distance(row:Dictionary,p:Vector2)->float:
 return p.distance_to(pair(row.pad_center_xz))
func update_focus(at:Vector3)->void:
 var now:=Vector2(at.x,at.z)
 if not now.is_finite() or focus.distance_squared_to(now)<2.25:return
 focus=now
 for row:Dictionary in SITES.data.sites:
  var id:int=row.address;var d:=_outside_distance(row,focus)
  if active.has(id):
   var lot:Node3D=active[id]
   if d>LEAVE_M:
    if distant.has(id):distant[id].show()
    active.erase(id);dormant.erase(id);bodies.erase(id);remove_child(lot);lot.queue_free();drops+=1
   elif d>PHYS_OUT_M and not dormant.has(id):
    _physics_focus(id,false)
   elif d<PHYS_IN_M and dormant.has(id):
    _physics_focus(id,true)
  elif d<NEAR_M and not errors.has(id):requested[id]=row
  else:requested.erase(id)
 set_process(not requested.is_empty() or not pending.is_empty())
func _exit_tree()->void:
 if not pending.is_empty():
  var path:String=pending.scene
  if ResourceLoader.load_threaded_get_status(path)!=ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
   ResourceLoader.load_threaded_get(path)
 pending.clear();requested.clear()
func _process(_dt:float)->void:
 if not pending.is_empty():
  var row:=pending;var id:=int(row.address);var path:String=row.scene;var status:=ResourceLoader.load_threaded_get_status(path)
  if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
  pending={};requested.erase(id)
  if status!=ResourceLoader.THREAD_LOAD_LOADED:errors[id]=str(status)
  else:
   var packed:=ResourceLoader.load_threaded_get(path) as PackedScene
   if packed==null:errors[id]="missing scene"
   elif not active.has(id) and _outside_distance(row,focus)<=NEAR_M:_install(row,packed)
 elif not requested.is_empty():
  var nearest:Dictionary={};var distance:=INF
  for row:Dictionary in requested.values():
   var d:=_outside_distance(row,focus)
   if d<distance:distance=d;nearest=row
  if not nearest.is_empty():
   # The DummyRenderer has no thread-safe mesh storage. Match the other site
   # streamers' serial QA path; normal Android still uses background loading.
   if DisplayServer.get_name()=="headless":
    var id:=int(nearest.address)
    requested.erase(id)
    var packed:=ResourceLoader.load(String(nearest.scene),"PackedScene") as PackedScene
    if packed==null:errors[id]="missing scene"
    elif not active.has(id) and _outside_distance(nearest,focus)<=NEAR_M:_install(nearest,packed)
   elif ResourceLoader.load_threaded_request(nearest.scene,"PackedScene",false)==OK:pending=nearest
   else:errors[int(nearest.address)]="request";requested.erase(int(nearest.address))
 set_process(not requested.is_empty() or not pending.is_empty())
func _install(row:Dictionary,scene:PackedScene)->void:
 var id:=int(row.address)
 if active.has(id):return
 var p:=pair(row.origin_xz);var height:float=land.height_local(p.x,p.y)
 var lot:=Node3D.new();lot.name="Address%d"%row.address;lot.set_meta("fictional_game_address",row.address);lot.set_meta("orom_household",row.household_id)
 var members:=household_member_ids(id)
 lot.set_meta("orom_residents",members.size());lot.set_meta("orom_resident_ids",members);lot.set_meta("orom_storeys",row.storeys)
 var house:=scene.instantiate() as Node3D
 if id==146:house.set_script(H22Passages)
 house.name="NativeHome";lot.add_child(house)
 house.rotation.y=deg_to_rad(float(row.yaw_deg));house.position=Vector3(p.x,height,p.y)
 if not house.has_node(row.anchors.gate) or not house.has_node(row.anchors.front):
  lot.free();errors[id]="missing native gate or front";return
 add_child(lot);active[id]=lot;loads+=1;peak=maxi(peak,active.size())
 preload("res://assets/yozgand_real/materials/native_house_plaster.gd").apply(house)
 preload("res://assets/yozgand_real/materials/regional_exterior_finish.gd").apply(house)
 if house.has_method("update_camera"):
  var cam:=get_viewport().get_camera_3d()
  if is_instance_valid(cam):house.update_camera(cam.global_position)
 if distant.has(id):distant[id].hide()
 _apron(lot,house.get_node(row.anchors.gate).global_position,pair(row.road_edge_xz))
 var original:Dictionary={}
 for obj:CollisionObject3D in lot.find_children("*","CollisionObject3D",true,false):original[obj]=obj.process_mode
 bodies[id]=original
 if _outside_distance(row,focus)>PHYS_OUT_M:_physics_focus(id,false)
func _physics_focus(id:int,enabled:bool)->void:
 if enabled:dormant.erase(id)
 else:dormant[id]=true
 # Disable only remote physics objects. Original household LOD scripts still
 # see the active camera; never freeze the high-detail art by disabling its root.
 for obj:CollisionObject3D in bodies.get(id,{}):
  obj.process_mode=int(bodies[id][obj]) if enabled else Node.PROCESS_MODE_DISABLED
func _apron(lot:Node3D,gate:Vector3,edge:Vector2)->void:
 var end:=Vector2(gate.x,gate.z)
 var forward:=edge.direction_to(end);var outer:=edge-forward*.12;end+=forward*.12
 var side:=forward.orthogonal()*.64;var steps:=maxi(3,ceili(outer.distance_to(end)/.4))
 var v:=PackedVector3Array();var uv:=PackedVector2Array();var kind:=PackedVector2Array()
 var colors:=PackedColorArray();var normals:=PackedVector3Array();var ix:=PackedInt32Array()
 for i in range(steps+1):
  var u:=float(i)/steps;var mid:=outer.lerp(end,u);var blend:=smoothstep(0.,1.,1.-minf(1.,mid.distance_to(end)/1.45))
  for signum:float in [-1.,1.]:
   var at:=mid+side*signum;var yy:=lerpf(float(land.height_local(at.x,at.y))+.024,gate.y+.010,blend)
   v.append(Vector3(at.x,yy,at.y));uv.append(Vector2(signum*.64,outer.distance_to(mid)));normals.append(Vector3.UP);kind.append(Vector2(.36,.64));colors.append(Color("#a69a86"))
  if i:
   var k:=i*2;ix.append_array(PackedInt32Array([k-2,k-1,k+1,k-2,k+1,k]))
 var arr:=[];arr.resize(Mesh.ARRAY_MAX);arr[Mesh.ARRAY_VERTEX]=v;arr[Mesh.ARRAY_NORMAL]=normals;arr[Mesh.ARRAY_TEX_UV]=uv;arr[Mesh.ARRAY_TEX_UV2]=kind;arr[Mesh.ARRAY_COLOR]=colors;arr[Mesh.ARRAY_INDEX]=ix
 var m:=ArrayMesh.new();m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arr);var vis:=MeshInstance3D.new();vis.name="CompactedGateApron";vis.mesh=m;vis.material_override=art;vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;lot.add_child(vis)
 var body:=StaticBody3D.new();body.name="ApronSupport";body.collision_layer=1;body.collision_mask=0;var hit:=CollisionShape3D.new();var solid:=ConcavePolygonShape3D.new();solid.backface_collision=true;solid.set_faces(m.get_faces());hit.shape=solid;body.add_child(hit);lot.add_child(body)

# The six historic scene trees remain byte-identical. Extend only this live
# district instance; no inherited mesh/LOD/collision behavior is replaced.
class H22Passages extends "res://assets/panj_housing/H22/house.gd":
 func _ready()->void:
  super._ready()
  add_to_group(&"orom_marked_house_passages")
  _register_passages()
 # Authored openings, not navigation through arbitrary geometry. Each entry names
 # the two *solid* wall pieces beside one lintel. A wall shared by two doors can
 # serve either, but never chooses a portal on a different floor or behind input.
 # Vector3 = threshold center (feet height); all 13 openings are 1.34 m wide.
 const PORTALS := [
  [10,12,Vector3(0.,0.,-6.4),true],
  [99,101,Vector3(-.97,0.,-3.35),false],
  [101,103,Vector3(-.97,0.,3.15),false],
  [104,106,Vector3(.97,0.,-3.15),false],
  [106,108,Vector3(.97,0.,-.40),false],
  [108,110,Vector3(.97,0.,3.20),false],
  [115,117,Vector3(4.79,0.,2.05),false],
  [118,120,Vector3(-.97,3.16,-2.12),false],
  [120,122,Vector3(-.97,3.16,2.40),false],
  [122,124,Vector3(-.97,3.16,4.80),false],
  [125,127,Vector3(.97,3.16,-3.40),false],
  [127,129,Vector3(.97,3.16,.25),false],
  [129,131,Vector3(.97,3.16,4.),false],
 ]
 const HALF_CLEAR_FINISH := .635 # 1.34 rough less two 3.5 cm visible timber reveals
 const JAMB_BAND := .345 # ±.98 m: rough half-opening .67 + capsule .29 + .02 m skin
 var _portal_by_shape:Dictionary={}

 func _register_passages()->void:
  for portal:Array in PORTALS:
   for i in 2:
    var side:=get_node_or_null("Static/Box%d"%int(portal[i])) as CollisionShape3D
    if side==null:continue
    if not _portal_by_shape.has(side):_portal_by_shape[side]=[]
    _portal_by_shape[side].append(portal)

 # Called only after a real static wall contact has already blocked held walking
 # input. The answer is a unit direction, not a move. Player still sweeps its
 # ordinary capsule; this method never changes position, controls or collision.
 func walkable_portal_hint(shape:Node,feet_world:Vector3,intent_world:Vector3)->Vector3:
  if not _portal_by_shape.has(shape):return Vector3.ZERO
  var p:=to_local(feet_world)
  var d:=global_basis.inverse()*intent_world;d.y=0.
  if d.length_squared()<.0001:return Vector3.ZERO
  d=d.normalized()
  var best:=INF;var hint:=Vector3.ZERO
  for portal:Array in _portal_by_shape[shape]:
   var gap:Vector3=p-Vector3(portal[2])
   var along_z:bool=portal[3]
   var normal:=Vector3.BACK if along_z else Vector3.RIGHT
   var axis:=Vector3.RIGHT if along_z else Vector3.BACK
   var across:=gap.dot(normal);var side:=gap.dot(axis)
   var forward:=d.dot(normal);var lateral:=d.dot(axis)
   # Both faces of this wall are usable; require intent toward this
   # particular throat, not retreat, parallel travel, or a deliberate turn away.
   if absf(gap.y)>.17 or absf(across)>.47 or (absf(across)>.12 and across*forward>=-.007) or absf(forward)<.64:continue
   if side*lateral>.28 or absf(side)<.34 or absf(side)>HALF_CLEAR_FINISH+JAMB_BAND or absf(side)>=best:continue
   best=absf(side)
   hint=-axis*signf(side)
  return (global_basis*hint).normalized() if best<INF else Vector3.ZERO
