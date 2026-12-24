extends RefCounted
## Local Solo road users, not cutscene motion. A stopped vehicle in our actual
## swept lane is a recoverable obstruction; a player behind us never is.
## Use existing physics bodies and the mapped motor road, not nearby footpaths.
const LEAD:=7.5
const CRAWL:=2.65
const STEP:=.55
const OFFSETS:=[2.45,-2.45,2.13,-2.13,2.85,-2.85,2.38,-2.38]
var owner_ref:WeakRef
var _poses:Array[Transform3D]=[]
var _stations:=PackedFloat64Array()
var _i:=0
var _reverse_until:=0
var _vel:=0.
var _future_poll:=0.
var _gap_open:=true
var deciding_parked:=false
var starts:=0
var finishes:=0
func busy()->bool:return owner_ref!=null and is_instance_valid(owner_ref.get_ref())
func active(c:RefCounted)->bool:return busy() and owner_ref.get_ref()==c
func cancel(c:RefCounted)->void:
 if active(c):owner_ref=null;_poses.clear();_stations.clear()
func _parked(p,car)->RigidBody3D:
 var nearby:=false
 for other in p.manager.visit.fleet.cars:
  if not is_instance_valid(other) or other.linear_velocity.length_squared()>.20:continue
  var rel:Vector3=car.body.to_local(other.global_position)
  if rel.z<-.7 and rel.z> -13. and absf(rel.x)<4.2 and absf(rel.y)<2.8:nearby=true;break
 if not nearby:return null
 var space:PhysicsDirectSpaceState3D=p.manager.road_space()
 for d:float in [.32,1.,2.,3.5,5.,7.,9.]:
  var q:Transform3D=car.at(car.s+d)
  car._probe.transform=Transform3D(q.basis,q*car._up);car._probe.motion=Vector3.ZERO
  var hits:=space.intersect_shape(car._probe,8)
  if hits.is_empty():continue
  for hit in hits:
   var r=hit.collider
   if r is RigidBody3D and r in p.manager.visit.fleet.cars and r.linear_velocity.length_squared()<.20 and car.body.to_local(r.global_position).z<-.7:return r
  return null
 return null
func _point(car,start:float,d:float,back:float,off:float,hold:float)->Vector3:
 var q:Transform3D=car.at(start+d)
 var f:=smoothstep(-back,-back+LEAD,d)*(1.-smoothstep(hold,hold+LEAD,d))
 return q.origin+q.basis.x*off*f
func _future_clear(p,car)->bool:
 # Do not pull out in front of oncoming or overtaking drivers. Include
 # player cars, commuting cars, scheduled shuttles and local service vehicles.
 var npc: Array=[]
 for n in [p.manager,p.manager.get_node_or_null("LocalRoadTraffic")]:
  if is_instance_valid(n):npc.append_array(n.live.values())
 var taxi=p.manager.get_parent()
 if is_instance_valid(taxi):
  npc.append(taxi)
  var west=taxi.get_node_or_null("WestSharedTaxi")
  if is_instance_valid(west) and is_instance_valid(west.car):npc.append(west.car)
  var service=taxi.get_node_or_null("PanjServiceTraffic")
  if is_instance_valid(service):npc.append_array(service.cars.values())
  var school=p.manager.get_node_or_null("SchoolMarketTaxis")
  if is_instance_valid(school):
   for u:Dictionary in school.units:
    if is_instance_valid(u.car):npc.append(u.car)
 for a in npc:
  if a==car or not is_instance_valid(a) or not is_instance_valid(a.body):continue
  if _closing(car.body,a.body,-a.body.global_basis.z*float(a.speed)):return false
 for a in p.manager.visit.fleet.cars:
  if is_instance_valid(a) and _closing(car.body,a,a.linear_velocity):return false
 return true
func _closing(me:Node3D,other:Node3D,v:Vector3)->bool:
 var r:=other.global_position-me.global_position
 if absf(r.y)>3.5 or r.length_squared()>220.*220. or v.length_squared()<.8:return false
 var f:=-me.global_basis.z;var ahead:=f.dot(r)
 if ahead< -42. or ahead>215. or absf(me.global_basis.x.dot(r))>8.:return false
 var longitudinal:=f.dot(v)
 return (ahead> -5. and longitudinal<-.8 and ahead<15.+absf(longitudinal)*17.) or (ahead<3. and longitudinal>1. and -ahead<8.+longitudinal*4.) or v.cross(f).length()>1.5 and r.length_squared()<18.*18.
func try_start(p,car)->bool:
 var other:=_parked(p,car)
 deciding_parked=is_instance_valid(other)
 if not deciding_parked:return false
 # Long, narrow bends and the ends of trips are not appropriate passing sites.
 if not _future_clear(p,car):car._yield_retry=.65;return false
 var key:=other.get_instance_id()
 if car._yield_peer!=key:car._yield_peer=key;car._yield_probe=0
 var slot:int=car._yield_probe%OFFSETS.size()
 car._yield_probe+=1;car._yield_retry=.4 if slot<OFFSETS.size()-1 else 1.8
 var gap:float=-car.body.to_local(other.global_position).z
 var back:=maxf(1.5,LEAD+5.2-gap)+(2.7 if slot>=6 else 0.)
 var off:float=OFFSETS[slot]
 var hold:=gap+4.8;var end:=hold+LEAD
 if not car.circuit and (car.s<back+2. or car.s+end>car.end_station-2.):return false
 var rows=p._segments(car.body.global_position)
 var poses:Array[Transform3D]=[car.body.global_transform];var sv:=PackedFloat64Array([car.s])
 var nr:=ceili(back/STEP);var nf:=ceili((back+end)/STEP)
 for k in range(1,nr+nf+1):
  var d:float=-back*k/nr if k<=nr else lerpf(-back,end,float(k-nr)/nf)
  var q:Transform3D=car.at(car.s+d)
  if k>nr:
   var at:=_point(car,car.s,d,back,off,hold)
   var v:=_point(car,car.s,d+.12,back,off,hold)-_point(car,car.s,d-.12,back,off,hold)
   if v.length_squared()<.005:return false
   q=Transform3D(Basis.looking_at(v.normalized(),Vector3.UP),at)
   if k==nr+nf:q=car.at(car.s+d)
  if k!=nr+nf:
   q.origin=p._centroid(q.origin,car)
   if not q.origin.is_finite():return false
  # All four corners plus both flank centres remain on mapped pavement.
  for x in [-.5,.5]:
   for z in [-.5,0.,.5]:
    var corner:Vector3=q*Vector3(x*(car._shape.size.x+.11),0,z*(car._shape.size.z+.15))
    if not p._on_road(Vector2(corner.x,corner.z),rows):return false
  if not car.clear_at(q) or not p._swept(car,poses[-1],q) or not p._support(q,car):return false
  poses.append(q);sv.append(car.s+d)
 _poses=poses;_stations=sv;_i=1;_reverse_until=nr;_vel=0.;_future_poll=0.;owner_ref=weakref(car);starts+=1
 return true
func tick(p,car,dt:float)->void:
 var reverse:=_i<=_reverse_until
 var current:Transform3D=car.body.global_transform
 var aim:=_poses[_i];var gap:=current.origin.distance_to(aim.origin)
 _future_poll-=dt
 if _future_poll<=0.:
  _future_poll=.25
  _gap_open=_future_clear(p,car)
 if not _gap_open:
  _vel=0.;car.speed=0.;car.skin._braking(true);return
 var target:=1.38 if reverse else CRAWL
 _vel=move_toward(_vel,target,1.4*dt)
 var move:=minf(gap,_vel*dt)
 var f:=minf(1.,move/maxf(.00001,gap))
 var next:=current.interpolate_with(aim,f)
 if not car.clear_at(next) or not p._swept(car,current,next):
  _vel=0.;car.speed=0.;car.skin._braking(true);return
 var steering:=(-current.basis.z).signed_angle_to(-next.basis.z,Vector3.UP)
 car.body.global_transform=next;car.s=lerpf(car.s,_stations[_i],f)
 car.speed=_vel;car.wheel_travel+=move
 car.skin._roll(-move if reverse else move,clampf(steering/maxf(dt,.001),-.42,.42));car.skin._braking(false)
 car.mode=&"backing_for_gap" if reverse else &"passing_parked_vehicle"
 if gap-move<.0005:
  car.body.global_transform=aim;car.s=_stations[_i]
  if _i==_reverse_until:_vel=0.
  _i+=1
  if _i>=_poses.size():
   finishes+=1;cancel(car);car._scan=0.;car._yield_probe=0;car._yield_wait=0.
