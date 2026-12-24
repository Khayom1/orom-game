extends RefCounted
## Solo-only recovery for an actual nose-to-nose encounter. Existing traffic
## still owns speed, route and collision. Only one car may manoeuvre at a time.
const Original=preload("yozgand.json")
const West=preload("west-neighborhood.json")
const Quarter=preload("panj-quarter.json")
const Rural=preload("res://game/rural_layout.gd")
const LOOKAHEAD:=[.45,1.3,2.3,3.8,5.6,7.4]
# Search back toward a widening on the same road. No sideways slides or U-turn.
const LENGTHS:=[5.,8.,12.,16.]
const OFFSETS:=[2.40,1.95,2.80,1.50,1.05,.65]
const CREEP:=1.65
# Verified unpaved recoverable verges next to the authored western
# carriageways. This is not permission to use arbitrary grass/sidewalk.
# Author tags follow exact road IDs, and bounded along-street intervals.
const WEST_BAYS:={
 "west:377212651":[Vector2(-455.32,139.55),Vector2(-421.00,190.00),Vector2(-422.76,209.25)],
 "west:377212634":[Vector2(-359.71,21.05)]
}
var stalled_pass:=preload("stationary_car_pass.gd").new()
var manager:Node
var subject:RefCounted
var blocker:WeakRef
var poses:Array[Transform3D]=[]
var miles:=PackedFloat32Array()
var progress:=0.
var velocity:=0.
var phase:=0 # Back into bay, let the other car through, go forward to lane.
var hold_clear:=0.
var next_probe:=0.
var near_contact_clearances:=0
var attempts:=0
var completed:=0
var started:=0

class _Road extends RefCounted:
 var a:Vector2
 var b:Vector2
 var half:float
 var outside_pad:float
 func _init(v:Vector2,w:Vector2,h:float,pad:=0.)->void:a=v;b=w;half=h;outside_pad=pad
 func permits(v:Vector2)->bool:
  var along:Vector2=b-a
  var t:float=(v-a).dot(along.normalized())
  var side:float=along.normalized().cross(v-a)
  return t>=-.045 and t<=along.length()+.045 and side<half-.035 and side>-(half+outside_pad)+.035

func setup(owner:Node)->void:manager=owner
func _xz(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func _segments(at:Vector3)->Array[_Road]:
 var point:=_xz(at)
 var rows:Array[_Road]=[]
 for data in [Original.data.roads,West.data.roads,Quarter.data.roads,Quarter.data.game_access]:
  for road:Dictionary in data:
   if road.get("kind","") in ["footway","path","steps","track-foot"] or float(road.width_m)<3.6:continue
   var line:Array=road.points
   for i in range(1,line.size()):
    var a:=Vector2(line[i-1][0],line[i-1][1]);var b:=Vector2(line[i][0],line[i][1])
    if a.distance_squared_to(b)<.01:continue
    if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b))<24.*24.:
     var half:=float(road.width_m)*.5
     rows.append(_Road.new(a,b,half))
     var key:String=road.id
     for bay:Vector2 in WEST_BAYS.get(key,[]):
      var center:=Geometry2D.get_closest_point_to_segment(bay,a,b)
      if center.distance_squared_to(bay)<2.4*2.4:
       var axis:Vector2=(b-a).normalized()
       var l:Vector2=Geometry2D.get_closest_point_to_segment(center-axis*24.,a,b)
       var r:Vector2=Geometry2D.get_closest_point_to_segment(center+axis*24.,a,b)
       if l.distance_squared_to(r)>1.:rows.append(_Road.new(l,r,half,.50))
 # The inner civic streets' authored 'width' is a half width. No footpath.
 var town:Node3D=manager.world.panj
 if at.distance_squared_to(town.global_position)<130.*130.:
  for street:Dictionary in Rural.CHASHMASOR_STREETS:
   var line:Array=street.points
   for i in range(1,line.size()):
    var a:=_xz(town.to_global(line[i-1]-town.LEGACY_ARRIVAL))
    var b:=_xz(town.to_global(line[i]-town.LEGACY_ARRIVAL))
    if a.distance_squared_to(b)>.01 and point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point,a,b))<24.*24.:
     rows.append(_Road.new(a,b,float(street.width)))
 return rows
func _on_road(v:Vector2,rows:Array[_Road])->bool:
 for row:_Road in rows:
  if row.permits(v):return true
 var corridor:Node3D=manager.world.corridor
 var p:Vector3=corridor.nearest(v)
 if not p.is_finite() or p.z>3.55 or p.x>corridor.length_m-5.:return false
 var i:=clampi(corridor.station.bsearch(p.x)-1,0,corridor.widths.size()-2)
 return p.z<minf(corridor.widths[i],corridor.widths[i+1])-.07

func near_opposing(car:RefCounted)->bool:
 if not is_instance_valid(car.body):return false
 for node:Node in [manager,manager.get_node_or_null("LocalRoadTraffic")]:
  if not is_instance_valid(node):continue
  for peer:RefCounted in node.live.values():
   if peer!=car and _near(car.body,peer.body):return true
 var taxi:=manager.get_parent()
 if _near(car.body,taxi.body):return true
 var west:=taxi.get_node_or_null("WestSharedTaxi")
 if is_instance_valid(west) and is_instance_valid(west.car) and _near(car.body,west.car.body):return true
 var service:=taxi.get_node_or_null("PanjServiceTraffic")
 if is_instance_valid(service):
  for peer:RefCounted in service.cars.values():
   if _near(car.body,peer.body):return true
 var fleet=manager.visit.fleet
 return fleet.is_driver() and _near(car.body,fleet.current)

func _near(a:Node3D,b:Node3D)->bool:
 return is_instance_valid(b) and a.global_position.distance_squared_to(b.global_position)<12.*12. and a.global_basis.z.dot(b.global_basis.z)<-.55

func _approach(car:RefCounted)->CollisionObject3D:
 var space:PhysicsDirectSpaceState3D=manager.road_space()
 for d:float in LOOKAHEAD:
  var q:Transform3D=car.at(car.s+d)
  car._probe.transform=Transform3D(q.basis,q*car._up);car._probe.motion=Vector3.ZERO
  var hits:=space.intersect_shape(car._probe,6)
  if hits.is_empty():continue
  for found:Dictionary in hits:
   var other:=found.collider as CollisionObject3D
   if not is_instance_valid(other) or (other.collision_layer & 16)==0:return null
   var facing:float=other.global_basis.z.dot(car.body.global_basis.z)
   if facing>=-.55 or car.body.to_local(other.global_position).z>=-3.:continue
   return other
  return null
 return null

func _other_route(other:CollisionObject3D)->Dictionary:
 for node:Node in [manager,manager.get_node_or_null("LocalRoadTraffic")]:
  if not is_instance_valid(node):continue
  for peer:RefCounted in node.live.values():
   if peer.body==other:return {"actor":peer,"station":peer.s,"pose":peer.at,"size":peer._shape.size,"commuter":true}
 var taxi:Node=manager.get_parent()
 if taxi.body==other:return {"actor":taxi,"station":taxi.station,"pose":taxi._pose,"size":taxi.HULL}
 var west:Node=taxi.get_node_or_null("WestSharedTaxi")
 if is_instance_valid(west) and is_instance_valid(west.car) and west.car.body==other:
  return {"actor":west.car,"station":west.car.station,"pose":west.car.pose,"size":west.car.collider_size}
 var service:Node=taxi.get_node_or_null("PanjServiceTraffic")
 if is_instance_valid(service):
  for peer:RefCounted in service.cars.values():
   if peer.body==other:return {"actor":peer,"station":peer.station,"pose":peer.pose,"size":peer.collider_size}
 var fleet=manager.visit.fleet
 if other is RigidBody3D and other in fleet.cars and fleet.is_driver() and fleet.current==other:
  # Player is never moved. Test directional clearance along their present
  # heading; the live hull keeps checking real player motion afterward.
  return {"actor":other,"station":0.,"size":Vector3(1.88,1.45,4.65),"pose":func(d:float)->Transform3D:
   var datum:Vector3=other.global_transform*other.get_visual_datum_local_m() if other.has_method("get_visual_datum_local_m") else other.global_position
   return Transform3D(other.global_basis,datum-other.global_basis.z*d)}
 return {}

func _support(p:Transform3D,car:RefCounted)->bool:
 var space:PhysicsDirectSpaceState3D=manager.road_space()
 for z in [car.front_axle,car.rear_axle]:
  var half:float=car.rear_tread_half if z==car.rear_axle else car.tread_half
  for x in [-half,half]:
   var foot:Vector3=p*Vector3(x,0,z)
   var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.58,foot-Vector3.UP*.44,car.support_mask))
   if hit.is_empty() or hit.normal.y<.78 or absf(hit.position.y-foot.y)>.24:return false
 return true

func _centroid(q:Vector3,car:RefCounted)->Vector3:
 var hit:Dictionary=manager.road_space().intersect_ray(PhysicsRayQueryParameters3D.create(q+Vector3.UP*.58,q-Vector3.UP*.44,car.support_mask))
 return Vector3.INF if hit.is_empty() or hit.normal.y<.78 else hit.position+Vector3.UP*.085

func _path_point(car:RefCounted,travel:float,dist:float,lateral:float)->Vector3:
 var p:Transform3D=car.at(car.s-travel)
 return p.origin+p.basis.x*(lateral*smoothstep(0.,dist,travel))

func _separate(a:Transform3D,sa:Vector3,b:Transform3D,sb:Vector3)->bool:
 # Horizontal oriented boxes, enlarged for mirrors, scan interval and braking.
 var ar:=_xz(a.basis.x).normalized();var af:=_xz(a.basis.z).normalized()
 var br:=_xz(b.basis.x).normalized();var bf:=_xz(b.basis.z).normalized()
 var v:=_xz(a.origin-b.origin)
 for axis in [ar,af,br,bf]:
  if absf(v.dot(axis))>absf(ar.dot(axis))*sa.x*.5+absf(af.dot(axis))*sa.z*.5+absf(br.dot(axis))*sb.x*.5+absf(bf.dot(axis))*sb.z*.5+.31:return true
 return false

func _plan(car:RefCounted,blocker_body:CollisionObject3D,other:Dictionary,dist:float,lateral:float,rows:Array[_Road])->Array[Transform3D]:
 var path:Array[Transform3D]=[]
 if car.s<dist+3. and not car.circuit:return path
 var step:=.80
 var count:=ceili(dist/step)
 for i in range(count,-1,-1):
  var k:=dist*float(i)/count
  var q:=_path_point(car,k,dist,lateral)
  var forward:=_path_point(car,k-.33,dist,lateral)-_path_point(car,k+.33,dist,lateral)
  if forward.length_squared()<.01:return []
  var basis:=Basis.looking_at(forward.normalized(),Vector3.UP)
  var pose:=Transform3D(basis,q)
  if i==0:pose=car.body.global_transform
  else:
   pose.origin=_centroid(q,car)
   if not pose.origin.is_finite():return []
  if i==count:
   # The bay must leave the other car's route open, not merely someone's
   # current stationary bumper. Check its forthcoming swept footprint.
   var pass_found:=false
   var align:float=other.pose.call(other.station).basis.z.dot(pose.basis.z)
   if align>-.62:return []
   for ahead in range(42):
    var moving:Transform3D=other.pose.call(float(other.station)+ahead*.75)
    if not moving.origin.is_finite():return []
    if not _separate(pose,car._shape.size,moving,other.size):
     return []
    if absf(pose.origin.y-moving.origin.y)<.5 and pose.basis.z.dot(moving.origin-pose.origin)>4.5:pass_found=true
   if not pass_found:return []
  for x:float in [-.5,.5]:
   for z:float in [-.5,0.,.5]:
    var edge:Vector3=pose*Vector3(x*(car._shape.size.x+.08),0,z*(car._shape.size.z+.10))
    if not _on_road(_xz(edge),rows):
     return []
  if not _support(pose,car):return []
  if i==0 and not car.clear_at(pose):
   if not _separating_clear(car,pose,path[-1],blocker_body):return []
  else:
   if not car.clear_at(pose):return []
   if i<count and not _swept(car,path[-1],pose):return []
  path.append(pose)
 path.reverse()
 return path

func _swept(car:RefCounted,a:Transform3D,b:Transform3D)->bool:
 car._probe.transform=Transform3D(a.basis,a*car._up)
 car._probe.motion=(b*car._up)-(a*car._up)
 var result:PackedFloat32Array=manager.road_space().cast_motion(car._probe)
 car._probe.motion=Vector3.ZERO
 return result.size()==2 and result[0]>.998

# A stopped pair may touch only the speculative margin. Permit the reverse
# step to separate from that one recognized bumper, never from a wall or a
# third person. Keep true geometrical hull checks and the same masks,
# including the oncoming vehicle itself, during the complete swept retreat.
func _separating_clear(car:RefCounted,a:Transform3D,b:Transform3D,peer:Node3D)->bool:
 if not is_instance_valid(peer):return false
 if b.origin.distance_squared_to(peer.global_position)<=a.origin.distance_squared_to(peer.global_position):return false
 var space:PhysicsDirectSpaceState3D=manager.road_space()
 for pose:Transform3D in [a,b]:
  car._probe.transform=Transform3D(pose.basis,pose*car._up);car._probe.motion=Vector3.ZERO
  for hit:Dictionary in space.intersect_shape(car._probe,8):
   if hit.collider!=peer:return false
 var saved:float=car._probe.margin
 car._probe.margin=0.
 var clear:bool=car.clear_at(a) and car.clear_at(b) and _swept(car,a,b)
 car._probe.margin=saved
 return clear

func try_start(car:RefCounted)->bool:
 if is_instance_valid(subject) or stalled_pass.busy():return false
 if stalled_pass.try_start(self,car):return true
 if stalled_pass.deciding_parked and car._yield_probe<stalled_pass.OFFSETS.size():return false
 var other:CollisionObject3D=stalled_pass._parked(self,car) if stalled_pass.deciding_parked else _approach(car)
 if not is_instance_valid(other):return false
 var info:=_other_route(other)
 if info.is_empty():return false
 var who:=other.get_instance_id()
 if car._yield_peer!=who:
  car._yield_peer=who;car._yield_probe=0
 # Lower ID keeps the lane initially. If the higher ID has no usable bay,
 # the other driver can try after two more seconds. Never begin simultaneously.
 if info.get("commuter",false) and car.id<int(info.actor.id) and car._yield_wait<3.4:return false
 var offlist:=OFFSETS
 # A car stopped facing the player may back into a verified passing pocket
 # on either side when there is no continuous pass around a bend. It stays
 # there, leaving the player's full footprint free, until they have passed.
 var player_bay:bool=stalled_pass.deciding_parked
 if player_bay:
  if not stalled_pass._future_clear(self,car):return false
  offlist=[-2.29,-2.16,-2.40,2.29,2.16]
 var i:int=(int(car._yield_probe/2) if player_bay else car._yield_probe)%(LENGTHS.size()*offlist.size())
 if not player_bay:car._yield_probe+=1
 attempts+=1
 var rows:=_segments(car.body.global_position)
 var path:=_plan(car,other,info,LENGTHS[i%LENGTHS.size()],offlist[i/LENGTHS.size()],rows)
 if path.is_empty():
  if (i+1)==LENGTHS.size()*offlist.size():car._yield_retry=1.70
  return false
 poses=path;miles.resize(path.size());miles[0]=0.
 for k in range(1,path.size()):miles[k]=miles[k-1]+path[k-1].origin.distance_to(path[k].origin)
 subject=car;blocker=weakref(other);hold_clear=0.;phase=0
 progress=0.;velocity=0.;next_probe=0.;started+=1
 return true

func _at_distance(distance:float)->Transform3D:
 var i:=clampi(miles.bsearch(distance)-1,0,poses.size()-2)
 return poses[i].interpolate_with(poses[i+1],clampf((distance-miles[i])/(miles[i+1]-miles[i]),0.,1.))

func _can_merge(car:RefCounted)->bool:
 var other:=blocker.get_ref() as Node3D
 if is_instance_valid(other):
  # Once the oncoming car is behind our bay by a full car length, it really
  # passed. If it turned away entirely, don't wait forever at the edge.
  var rel:Vector3=car.body.to_local(other.global_position)
  if rel.z<5.2 and rel.length_squared()<34.*34.:return false
 for pose:Transform3D in poses:
  if not car.clear_at(pose):return false
 for ahead:float in [1.5,3.5,7.5]:
  if not car.clear_at(car.at(car.s+ahead)):return false
 return true

func active(car:RefCounted)->bool:return subject==car or stalled_pass.active(car)
func cancel(car:RefCounted)->void:
 stalled_pass.cancel(car)
 if subject!=car:return
 subject=null;blocker=null;poses.clear();miles.clear()

func tick(car:RefCounted,dt:float)->void:
 if stalled_pass.active(car):stalled_pass.tick(self,car,dt);return
 if phase==1:
  car.mode=&"waiting_to_pass";car.skin._braking(true);car.speed=0.
  next_probe-=dt
  if next_probe<=0.:
   next_probe=.20
   if _can_merge(car):hold_clear+=.20
   else:hold_clear=0.
   if hold_clear>=.40:phase=2
  return
 var length:=miles[-1]
 var remaining:=length-progress if phase==0 else progress
 var target:=minf(CREEP,sqrt(maxf(0.,2.*2.3*remaining)))
 var advance:=minf(remaining,move_toward(velocity,target,dt*1.35)*dt)
 if advance>0.000001:
  var next:=progress+advance*(1. if phase==0 else -1.)
  var pose:=_at_distance(next)
  var travel_clear:bool=car.clear_at(pose) and _swept(car,car.body.global_transform,pose)
  if not travel_clear and phase==0 and progress<1.05:
   travel_clear=_separating_clear(car,car.body.global_transform,pose,blocker.get_ref())
   if travel_clear:near_contact_clearances+=1
  if not travel_clear or not _support(pose,car):
   velocity=0.;car.speed=0.;car.skin._braking(true);return
  velocity=advance/dt;car.speed=velocity;progress=next
  var steering:float=(-car.body.global_basis.z).signed_angle_to(-pose.basis.z,Vector3.UP)
  car.body.global_transform=pose;car.wheel_travel+=advance
  car.skin._roll(-advance if phase==0 else advance,clampf(steering/dt,-.45,.45))
  car.skin._braking(target<velocity-.1)
 car.mode=&"pulling_aside" if phase==0 else &"rejoining_lane"
 if remaining<=.003:
  if phase==0:phase=1;car.speed=0.;velocity=0.
  else:completed+=1;cancel(car);car._scan=0.
