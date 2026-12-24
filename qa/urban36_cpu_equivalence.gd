extends SceneTree
## Compare old full scans and live engine modifier outputs against the exact
## indexed crossings and the immutable taxi/traffic held-pose path.
const Seat=preload("res://game/people/seated_near.gd")
const Plan=preload("res://game/rural_layout.gd")
const Guard=preload("res://game/people/street_clearance.gd")
const Rows=preload("res://game/people/roster.json")
var failures:=0
var rays:=0
func _initialize()->void:call_deferred("run")
func oracle(point:Vector2,eq:bool)->bool:
 for row:Dictionary in Plan.CHASHMASOR_STREETS:
  var w:float=row.width+.30
  for i in range(1,row.points.size()):
   var a:Vector3=row.points[i-1];var b:Vector3=row.points[i]
   var u:=Vector2(a.x,a.z);var v:=Vector2(b.x,b.z)
   if not Rect2(u,Vector2.ZERO).expand(v).grow(w).has_point(point):continue
   var d:=Geometry2D.get_closest_point_to_segment(point,u,v).distance_squared_to(point)
   if d<w*w or (eq and d==w*w):return true
 return false
func check(p:Vector2)->void:
 for eq in [false,true]:
  rays+=1
  if oracle(p,eq)!=Guard.on_panj_lane(p,eq):failures+=1
func capture(rig:Skeleton3D,arr:Array)->void:
 arr.clear()
 for j in rig.get_bone_count():arr.append(rig.get_bone_global_pose(j))
func run()->void:
 for x in range(249,338):
  for y in range(1478,1581):check(Vector2(x+.481,y+.419))
 for road:Dictionary in Plan.CHASHMASOR_STREETS:
  var w:float=road.width+.30
  for i in range(1,road.points.size()):
   var a:Vector3=road.points[i-1];var b:Vector3=road.points[i]
   var u:=Vector2(a.x,a.z);var v:=Vector2(b.x,b.z);var n:=(v-u).normalized().orthogonal()
   for t:float in [0.,.5,1.]:
    for q:float in [-1.001,-1.,-.999,0.,.999,1.,1.001]:check(u.lerp(v,t)+n*w*q)
 print("OCCUPANCY lane comparisons ",rays," errors ",failures)
 var host:=Node3D.new();root.add_child(host)
 var keys={};var max_distance:=0.;var min_dot:=1.;var live_ticks:=0;var baked_ticks:=0
 for p:Dictionary in Rows.data:
  if keys.has(p.art):continue
  keys[p.art]=true
  var sc:PackedScene=load("res://game/people/rigs/"+String(p.art)+"_LOD1.scn")
  var a:=Seat.new();var b:=Seat.new();host.add_child(a);host.add_child(b)
  a.setup(p,sc,false);b.setup(p,sc,false)
  var ref:Array=[];var baked:Array=[];var counts:=[0,0]
  a.rig.skeleton_updated.connect(func():capture(a.rig,ref);counts[0]+=1)
  b.rig.skeleton_updated.connect(func():capture(b.rig,baked);counts[1]+=1)
  a.set_process(false);b.freeze_cabin_pose()
  for step in 15:
   host.position=Vector3(9.,-2.,12.)+Vector3.BACK*step*1.12;host.rotation.x=.13*step
   if step==4:a.set_voice_level(.45);b.set_voice_level(.45)
   if step==10:a.set_voice_level(0);b.set_voice_level(0)
   await process_frame
   if step>=2 and step not in [4,10]:
    if ref.is_empty():failures+=1;continue
    for j in ref.size():
     var t:Transform3D=b.rig.get_bone_global_pose(j)
     var s:Transform3D=ref[j];max_distance=maxf(max_distance,t.origin.distance_to(s.origin))
     min_dot=minf(min_dot,absf(t.basis.orthonormalized().get_rotation_quaternion().dot(s.basis.orthonormalized().get_rotation_quaternion())))
  print("HELD ",p.art," callbacks=",counts)
  live_ticks+=counts[0];baked_ticks+=counts[1]
  a.queue_free();b.queue_free();await process_frame
 if max_distance>.00025 or min_dot<.99998 or live_ticks<=baked_ticks:failures+=1
 print("HELD total rigs=",keys.size()," callbacks=",live_ticks,"→",baked_ticks," local bone max error m=",max_distance," worst abs qdot=",min_dot," failures=",failures)
 quit(int(failures>0))
