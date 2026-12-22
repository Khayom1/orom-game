extends SceneTree
## Peer test: actual indexed geometry; this never changes physics or v1 bytes.
const Visual := preload("res://runtime/stage/stage_visual.gd")
const Chassis := preload("res://runtime/chassis/road_chassis_3d.gd")
const REVISION := "orom.lr127.vehicle-art/2-swept-opening"
const EPS := 0.00002
var checks:=0
var failure:Array[String]=[]
var rows:Dictionary={}

func ck(b: bool, message: String) -> void:
 checks+=1
 if not b:
  failure.append(message)

func _initialize() -> void:
 call_deferred("verify")

func xyz(d:Array) -> Vector3:
 return Vector3(d[0],d[1],d[2])

func tris(mesh:Mesh) -> Array:
 var ans:Array=[]
 for s in mesh.get_surface_count():
  var a:=mesh.surface_get_arrays(s)
  var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
  for i in range(0,idx.size(),3):
   var x:=pos[idx[i]]
   var y:=pos[idx[i+1]]
   var z:=pos[idx[i+2]]
   ans.append([x,y,z,AABB(x,Vector3.ZERO).expand(y).expand(z).grow(0.00001),mesh.surface_get_material(s).resource_name])
 return ans

# A collision is reported only for an actual segment cutting an actual triangle;
# AABBs accelerate candidate selection but are not credited as surface crossings.
func intersect(wheel:MeshInstance3D, body:MeshInstance3D, bt:Array) -> Dictionary:
 var local:=body.global_transform.affine_inverse()*wheel.global_transform
 var ob:=local*wheel.mesh.get_aabb()
 var eligible:Array=[]
 var hit:Dictionary={}
 for t:Array in bt:
  if ob.intersects(t[3]): eligible.append(t)
 if eligible.is_empty(): return hit
 var a:=wheel.mesh.surface_get_arrays(0)
 var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
 var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
 for h in pos.size(): pos[h]=local*pos[h]
 for i in range(0,idx.size(),3):
  var p:=pos[idx[i]]
  var q:=pos[idx[i+1]]
  var r:=pos[idx[i+2]]
  var box:=AABB(p,Vector3.ZERO).expand(q).expand(r).grow(.00001)
  for t:Array in eligible:
   if not box.intersects(t[3]): continue
   if Geometry3D.segment_intersects_triangle(p,q,t[0],t[1],t[2])!=null or       Geometry3D.segment_intersects_triangle(q,r,t[0],t[1],t[2])!=null or       Geometry3D.segment_intersects_triangle(r,p,t[0],t[1],t[2])!=null or       Geometry3D.segment_intersects_triangle(t[0],t[1],p,q,r)!=null or       Geometry3D.segment_intersects_triangle(t[1],t[2],p,q,r)!=null or       Geometry3D.segment_intersects_triangle(t[2],t[0],p,q,r)!=null:
    hit[t[4]]=int(hit.get(t[4],0))+1
 return hit

func flat_support(wheel:MeshInstance3D, roll:Node3D) -> Array[int]:
 var a:=wheel.mesh.surface_get_arrays(0)
 var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
 var ymin:=INF
 var ymax:=-INF
 # .75° only samples 0..30°, including exact 7.5° and 15° mid-facet
 # phases for near and far. The visual tire radial contact profile repeats.
 for i in range(41):
  roll.rotation.x=deg_to_rad(i*.75)
  var py:=INF
  var tx:=wheel.global_transform
  for p:Vector3 in pos: py=minf(py,(tx*p).y)
  ymin=minf(ymin,py)
  ymax=maxf(ymax,py)
 roll.rotation.x=0
 return [roundi(ymin*1e6),roundi(ymax*1e6)]

func verify() -> void:
 var manifest: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://generated/manifest.json"))
 var v:=Visual.new()
 ck(manifest.get("geometry_revision","")==REVISION,"expected exact v2 geometry")
 ck(v.models.size()==8,"eight independent authored models")
 if manifest.get("geometry_revision","")!=REVISION:
  print("ARCH_RESULT "+JSON.stringify({"checks":checks,"failures":failure,"models":rows}))
  quit(2)
  return
 var kept:Array[Node3D]=[]
 for key:String in v.models:
  var car:=Chassis.new()
  var md:Dictionary=manifest.models[key]
  ck(car.configure(key),key+":actual_chassis_configures")
  var s:=car.get_vehicle_spec()
  var tire:=float(s.radius)
  var track:Vector2=s.track
  var steer:=deg_to_rad(float(s.steer_deg))
  var w:=float(s.wb)
  var bump:Vector2=s.bump
  var droop:Vector2=s.droop
  var limit:=atan2(w,maxf(w/tan(steer)-track.x*.5,.05))
  ck(absf(limit-float(md.visual_suspension_opening_si.front_inside_max_steer_rad))<EPS,key+":physical_worst_inside_angle")
  var mounted:=v.attach(car,{"model_key":key,"paint":"silver","paint_rgb_hex":"#AAAEB0"})
  ck(not mounted.is_empty(),key+":exact_art_mount")
  if mounted.is_empty():
   car.free()
   continue
  car.position=Vector3(kept.size()*13,float(s.cg),0)
  root.add_child(car)
  kept.append(car)
  var datum:=car.get_visual_datum_local_m()
  var data:Dictionary={"physical_track_m":[track.x,track.y],"physical_wheelbase_m":w,
   "front_inside_max_yaw_deg":rad_to_deg(limit),"bump_travel_mm":[roundi(bump.x*1000),roundi(bump.y*1000)],
   "droop_travel_mm":[roundi(droop.x*1000),roundi(droop.y*1000)],"lods":{}}
  for lod:String in ["near","far"]:
   var near:=lod=="near"
   v.set_far(mounted,not near)
   var children:Array=mounted[lod]
   var body:MeshInstance3D=children[0]
   var cabin:MeshInstance3D=mounted.near[1]
   var body_tris:=tris(body.mesh)
   var cabin_tris:=tris(cabin.mesh) if near else []
   var actual_tris:=0
   var surfaces:=0
   for item:MeshInstance3D in children:
    surfaces+=item.mesh.get_surface_count()
    for c in item.mesh.get_surface_count():
     var arr:=item.mesh.surface_get_arrays(c)
     var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
     actual_tris+=floori(idx.size()/3.0)
   ck(actual_tris==int(md.visible_budget[lod].triangles) and actual_tris<(4200 if near else 1851) and
      surfaces==int(md.visible_budget[lod].surfaces) and surfaces==(8 if near else 6),key+"/"+lod+":native_surface_and_triangle_budget")
   var checked:=0
   var contact_errors:=0
   var joint_error:=0.0
   var phase_um:Array=[]
   var collide:Dictionary={}
   for i in 4:
    var hub:Node3D=mounted.hubs[i]
    var roll:Node3D=mounted.rolls[i]
    var wheel:MeshInstance3D=children[i+(2 if near else 1)]
    var authored:=xyz(md.wheels[Visual.WHEELS[i]].position_m)
    joint_error=maxf(joint_error,Vector2(datum.x+authored.x-hub.position.x,datum.z+authored.z-hub.position.z).length())
    var h0:=hub.position.y
    var rest:=wheel.global_position.y+(wheel.transform*wheel.mesh.get_aabb()).position.y
    if absf(rest)>EPS: contact_errors+=1
    phase_um=flat_support(wheel,roll)
    var maxb:=bump.x if i<2 else bump.y
    var mind:=droop.x if i<2 else droop.y
    # Bump/droop endpoints and at least 35/80 mm former challenge/three
    # phases are measured on every exact tire in both LODs.
    var travel:=[-mind,0.,.035,.080,maxb]
    var turns:=[-limit, -limit*.5, 0.,limit*.5,limit] if i<2 else [0.]
    for dy:float in travel:
     hub.position.y=h0+dy
     for angle:float in turns:
      hub.rotation.y=angle
      for spin:float in [0.,PI/24.0,PI/12.0]:
       roll.rotation.x=spin
       var h:=intersect(wheel,body,body_tris)
       var c:=intersect(wheel,cabin,cabin_tris) if near else {}
       checked+=1
       if not h.is_empty() or not c.is_empty():
        collide[Visual.WHEELS[i]+"/y"+str(roundi(dy*1000))+"/steer"+str(rad_to_deg(angle))+"/roll"+str(roundi(rad_to_deg(spin)))]=[h,c]
    hub.position.y=h0
    hub.rotation.y=0
    roll.rotation.x=0
   ck(joint_error<EPS,key+"/"+lod+":all_four_exact_wheel_hub_planar_joins")
   ck(contact_errors==0,key+"/"+lod+":all_four_nominal_loaded_treads_on_flat_plane")
   ck(collide.is_empty(),key+"/"+lod+":no_wheel_vs_body_trim_glass_or_cabin_crossing")
   data.lods[lod]={"tested_wheel_poses":checked,"crossings":collide,"triangles":actual_tris,"surfaces":surfaces,
    "max_planar_socket_error_um":roundi(joint_error*1e6),"facet_flat_phase_minmax_um":phase_um}
  rows[key]=data
 for n in kept: n.free()
 print("ARCH_RESULT "+JSON.stringify({"schema":"orom.lr127.swept-opening-native/1","checks":checks,"failures":failure,
   "engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"models":rows}))
 quit(0 if failure.is_empty() else 1)
