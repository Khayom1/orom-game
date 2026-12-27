extends Node
## One actual six-rear-seat Sprinter, distinct from the ten general taxis.
## Children walk along existing mapped footways; only safe physical route
## segments may materialize a bus. One stable named adult and rider ledger.
const Book=preload("school_taxi_register.gd")
const Rider=preload("school_minibus_rider.gd")
const BusCabin=preload("school_minibus_cabin.gd")
const Car=preload("regional_traffic_car.gd")
const Tracks=preload("school_taxi_track.gd")
const Calendar=preload("res://game/people/district_schedule.gd")
const FleetCatalog=preload("res://game/yozgand/road_vehicle_catalog.gd")
const ID:=2300055
const DRIVER:=Book.MINIBUS_DRIVER
const PUPILS:=Book.MINIBUS_PUPILS
# Existing market clock = one real second per game minute. A 7km route
# needs a plausible game-clock journey, but actual observed bodies always
# retain their original physical speeds and braking. Only distant/off-view
# route cursor progression represents compressed clock time.
const FAR_TRAVEL_MIN:=22.
const START_PICKUP:=380.
const TARGET_DEPARTURE:=410.
const LAST_DEPARTURE:=430.
const DISMISSAL:=746.
# Five in-game hours are 300 minutes on the shared world clock,
# independent of wall time or rendering speed.
const SCHOOL_VISIT_MINUTES:=300.
const SCHOOL_BELL:=465.
const RETURN_DEADLINE:=790.
const RETURN_LATEST:=820.
const HOME_STOP_SLOT:=-1
const TOWN_STOP_SLOT:=3
var reg:Node
var d:Node3D
var track:RefCounted
var car:RefCounted
var profile:Dictionary={}
var day:=-1
var station:=0.
var phase:="idle"
var riders:Dictionary={}
var boarded:Dictionary={}
var claimed:Dictionary={}
var scan:=0.
var board_at:=0.
var dispatched:=0
var school_arrivals:=0
var homecomings:=0
var actual_boardings:=0
var dropped_before_bell:=0
var return_boarded:=0
var late_riders:=0
var matured:=false
var setup_minute:=-1.
var current_minute:=0.
var mount_attempts:=0
var mount_rejections:=0
var visibility_holds:=0
var last_depart:=0.
var last_arrive:=0.
var school_ready_at:=0.
var child_drop_index:=0
var child_drop_count:=0
func setup(owner:Node)->void:reg=owner
func _physics_process(dt:float)->void:
 if not is_instance_valid(reg) or not reg.route.ready or not reg.visit.active() or reg.visit._app_paused or not reg.visit._app_focused or reg.visit.visit_controls.menu_open:return
 if not is_instance_valid(d):d=reg.world.get_node_or_null("DistrictMarketLife/DistrictResidents")
 if not is_instance_valid(d) or d.rows.is_empty():return
 if track==null:
  track=Tracks.new();track.build(reg,HOME_STOP_SLOT,TOWN_STOP_SLOT)
  track.add_child_dropoff(reg.world)
  for m:Dictionary in FleetCatalog.ROSTER.data.models:
   if m.model=="mercedes_sprinter":profile=m.duplicate(true);break
  if profile.is_empty():return
  # The unique service track must be independently audited at full actual
  # Sprinter hull and axle footprint before this service is enabled. Generic
  # commuter admission remains wide_trunk and is never modified.
  profile.erase("wide_trunk")
 var now:float=float(reg.clock.START)+reg.clock.elapsed
 if setup_minute<0.:setup_minute=now
 var observer:Vector3=reg.interest_eye(track.point(station),d.player.global_position) if reg.has_method("interest_eye") else d.player.global_position
 tick(dt,now,observer)
func _available(id:String)->bool:
 if claimed.has(id):return true
 if d.taxi_claims.has(id) or is_instance_valid(d.room_for(id)) or d.passage.trip.has(id) or d.village_motion.trips.has(id) or d.village_motion.seated.has(id) or d.home_life.live.has(id) or d.street.live.has(id):return false
 return true
func _lease(id:String)->bool:
 if not _available(id):return false
 if claimed.has(id):return true
 if d.walkers.has(id):
  var a:CharacterBody3D=d.walkers[id]
  if is_instance_valid(a) and d._watched(a.global_position) and a.global_position.distance_squared_to(d.player.global_position)<45.*45.:return false
  d._remove(id)
 d.taxi_claims[id]=true;claimed[id]=true;return true
func _cease(id:String)->void:
 if claimed.erase(id):d.taxi_claims.erase(id)
func _eligible(id:String)->bool:
 return d.rows.has(id) and not Book.Ownership.owns_car(id) and not id in Book.DRIVERS and d.rows[id].category=="student" and d.rows[id].school=="panj_town_existing" and d.rows[id].shift=="morning"
func _door(home:bool)->Vector3:
 var p:Vector3=track.home_curb if home else track.town_curb
 var origin:Vector3=track.home_origin if home else track.town_origin
 var h:=Vector2(p.x-origin.x,p.z-origin.z).normalized()
 return p+Vector3(h.x,0,h.y)*.52
func _curb(home:bool,slot:int)->Vector3:
 if home:
  var pose:Transform3D=track.pose(0.)
  return _door(true)+pose.basis.z*(.45+slot*.59)
 # Panj berth is angled; staggering on chassis axis placed the last two
 # children roadward. A longitudinal queue on the mapped west footway
 # avoids actual traffic, vehicle overhang and existing furniture.
 var town:Node3D=reg.world.panj
 var door:Vector3=town.to_local(_door(false))
 return town.to_global(Vector3(door.x-.15,door.y,door.z-(.50+slot*.62)))
func _path(row:Dictionary,home:bool,slot:int)->PackedVector3Array:
 if home:return Book.house_path(row,_curb(true,slot))
 # Native resident-capsule A* over the authored western footway found
 # this measured sparse path, avoiding existing furniture at
 # (-15.95,-39.72) and (-17.06,-39.23). No runtime path-grid overhead.
 var town:Node3D=reg.world.panj
 var path:=PackedVector3Array([_curb(false,slot)])
 for q:Vector2 in [Vector2(-16.0,-19.0),Vector2(-15.9,-19.9),Vector2(-21.9,-42.)]:
  path.append(town.to_global(Vector3(q.x,0,q.y)))
 return path
func _spawn_pupil(id:String,slot:int,home:bool)->bool:
 if riders.has(id) or not _eligible(id) or not home and d.taxi_claims.has(id) and not claimed.has(id):return false
 var row:Dictionary=d.rows[id];var path:=_path(row,home,slot);if path.size()<2:return false
 if home and not _lease(id):return false
 if not home:path.reverse()
 var r:=Rider.new();r.prepare(d,row,path,slot)
 riders[id]={"r":r,"state":"to_stop" if home else "class","due":0.}
 if not home:
  # A new session opened during class recovers only an existing attendance
  # record; no fictitious outbound boardings/deliveries are counted.
  d.taxi_visits[id]="panj_school"
 return true
func _admit(now:float,minute:float)->void:
 if phase!="idle" or not Calendar.school_open(floori(now)):return
 var today:=floori(now/1440.)
 if today==day or minute<START_PICKUP or minute>RETURN_DEADLINE or minute>=LAST_DEPARTURE and minute<465.:return
 if not _lease(DRIVER):return
 day=today;station=0.;school_ready_at=0.;child_drop_index=0
 if is_instance_valid(car):
  # Re-admit the driver to the retained parked shell, not a second bus.
  car.skin.set_detail(false);car.s=0.;car.speed=0.
 if minute>=LAST_DEPARTURE:
  # World can start at 08:00; students currently attending are the only
  # legitimate recovery passengers. The minibus awaits dismissal, no forged
  # record of a ride that was not simulated.
  if minute<465. or minute>RETURN_DEADLINE:_cease(DRIVER);return
  station=track.market;phase="class_wait"
  # Recovery follows the actual school timetable, not an invented boarding.
  school_ready_at=_return_ready_time(day,SCHOOL_BELL+day*1440.)
  for slot in PUPILS.size():
   var id:String=PUPILS[slot]
   if _eligible(id) and Calendar.at(d.rows[id],floori(now)).get("site","")=="panj_school":_spawn_pupil(id,slot,false)
  if riders.is_empty():phase="idle";_cease(DRIVER)
 else:
  phase="home_pickup"
  for slot in PUPILS.size():_spawn_pupil(PUPILS[slot],slot,true)
func _unload_car()->void:
 for e:Dictionary in riders.values():e.r.unseat()
 if is_instance_valid(car):car.release()
 car=null
func _maybe_car(eye:Vector3)->void:
 var pos:Vector3=track.point(station);var gap:=pos.distance_to(eye)
 if is_instance_valid(car) and gap>250. and not reg._visible(pos,profile):_unload_car()
 if is_instance_valid(car):
  gap=car.body.global_position.distance_to(eye)
  if gap<19. and not car.skin.near_model:car.skin.set_detail(true)
  elif gap>25. and car.skin.near_model:car.skin.set_detail(false)
  return
 if gap>232. or reg.visit.fleet.visual==null:return
 # Prewarm outside the native skin radius; after first setup never create
 # this existing vehicle inside a watched view. A true initial rank may be
 # admitted while preparing the spawn, just like other parked service cars.
 var initial_rank:bool=not matured and setup_minute>=0. and current_minute-setup_minute<=1. and (phase=="home_pickup" and station<.035 or phase=="class_wait" and absf(station-track.market)<.035)
 if not initial_rank and gap<195. and reg._visible(pos,profile):
  visibility_holds+=1;return
 var n:=Car.new()
 var spec={"model":"mercedes_sprinter","role":&"regional_school_minibus","label":"","tint":"d4c6aa","driver_model":0,"driver_id":DRIVER,"traffic_profile":profile,"household_driver":d.rows[DRIVER]}
 mount_attempts+=1
 if not n.mount(reg,{"id":ID,"depart":floori(last_depart),"direction":0,"station":station},track,spec):
  mount_rejections+=1;return
 car=n;matured=true
 car.body.set_meta(&"school_minibus",true);car.body.set_meta(&"taxi_driver",DRIVER);car.body.set_meta(&"passenger_limit",BusCabin.CENTRES.size())
 if phase not in ["outbound","inbound"]:car.speed=0.
func _drive(dt:float,eye:Vector3,goal:float)->bool:
 if is_instance_valid(car):
  car.end_station=goal;car.tick(dt);station=car.s
 else:
  var p:Vector3=track.point(station);var gap:=p.distance_to(eye)
  # Keep logical timetable progress when visibility forbids creation.
  # Within the warm envelope advance at the real speed on the same route,
  # not a far-road accelerated jump. A watched terminal must dock with the
  # real body, so pupils cannot emerge from a nonexistent bus in view.
  var next:float=station+dt*track.cap(station)
  if gap>250. and not reg._visible(p,profile):
   var leg_time:float=track.outbound_time if phase=="outbound" else track.data.seconds-track.outbound_time
   next=minf(track.data.estimate(track.virtual_time(station)+dt*leg_time/FAR_TRAVEL_MIN),station+maxf(dt*track.cap(station),gap-250.))
  station=minf(goal,next)
  if station>=goal-.03 and eye.distance_to(track.point(goal))<190.:return false
 return station>=goal-.03
func _step_board(now:float,eye:Vector3,dt:float,home:bool)->void:
 var moving:=is_instance_valid(car)
 var p:Vector3=track.point(station)
 for e:Dictionary in riders.values():
  if e.state=="to_stop":e.r.step(dt,eye)
 if now<board_at or not moving and eye.distance_to(p)<190.:return
 for id:String in riders:
  var e:Dictionary=riders[id];var r:RefCounted=e.r
  if e.state!="to_stop" or not r.arrived:continue
  if not r.at_door:
   var door:Vector3=_door(home)
   r.start(PackedVector3Array([r.position,door]));r.at_door=true
   if is_instance_valid(r.body):r.body.follow_once(PackedVector3Array([door]))
   return
  if boarded.size()>=BusCabin.CENTRES.size() or not BusCabin.allowed(r.p,r.slot):return
  r.board();boarded[id]=r.slot;e.state="aboard";board_at=now+1.2;actual_boardings+=1
  if not home:return_boarded+=1
  return
func _depart(now:float,home:bool)->void:
 for id:String in riders.keys():
  if riders[id].state=="to_stop":
   # No child disappears into a ride after a missed departure. Only a
   # real rider who reached and entered the door gets the travel claim.
   if home:
    _fallback(riders[id].r,true);riders.erase(id);late_riders+=1
 if boarded.is_empty() and home:
  _finish_shift();return
 phase="outbound" if home else "inbound";last_depart=now;dispatched+=1
 if is_instance_valid(car):car.speed=0.;car.hold_time=0.
static func _return_ready_time(service_day:int, arrived_abs:float)->float:
 return maxf(service_day*1440.+DISMISSAL,arrived_abs+SCHOOL_VISIT_MINUTES)
func _drop(now:float,home:bool)->void:
 if not home:school_ready_at=_return_ready_time(day,now)
 for id:String in boarded.keys():
  var e:Dictionary=riders[id];var r:RefCounted=e.r;r.unseat()
  var path:=_path(r.p,home,r.slot)
  if home:path.reverse()
  path.insert(0,_door(home))
  r.start(path);e.state="home_walk" if home else "school_walk"
 boarded.clear();phase="home_walk" if home else "class_wait";last_arrive=now
 if is_instance_valid(car):car.speed=0.
# Five pupils from 123, 133, 134 and 135 use three nearer return stops.
# The pupil from 132 retains the validated shared rank and mapped gate.
# Paths follow measured child-capsule-cleared pedestrian joins.
static func child_drop_path(row:Dictionary,door:Vector3)->PackedVector3Array:
 var points:=PackedVector3Array([door])
 match int(row.address):
  123:
   for q:Vector2 in [Vector2(-69.99,336.4),Vector2(-63.2287,319.3258),Vector2(-61.54167,314.619),Vector2(-54.42,292.96),Vector2(-51.94,285.52),Vector2(-52.80649,285.25413)]:points.append(Vector3(q.x,0.,q.y))
  135:
   for q:Vector2 in [Vector2(-212.84,308.38),Vector2(-218.8,270.2),Vector2(-218.75,268.25),Vector2(-217.70518,267.85737)]:points.append(Vector3(q.x,0.,q.y))
  133:
   for q:Vector2 in [Vector2(11.16,114.27),Vector2(41.02,65.14),Vector2(72.26,32.36),Vector2(78.,38.5),Vector2(79.13671,38.98513)]:points.append(Vector3(q.x,0.,q.y))
  134:
   for q:Vector2 in [Vector2(11.13,114.33),Vector2(25.37,91.36),Vector2(31.,95.),Vector2(31.27507,94.94579)]:points.append(Vector3(q.x,0.,q.y))
  _:return PackedVector3Array()
 return points
func _drop_near_homes(now:float)->void:
 if now<board_at:return
 if child_drop_index>=track.child_drop_stops.size():phase="inbound";return
 var stop:Dictionary=track.child_drop_stops[child_drop_index]
 for id:String in boarded.keys():
  var e:Dictionary=riders[id];var r:RefCounted=e.r
  if int(r.p.address) not in stop.addresses:continue
  var path:=child_drop_path(r.p,stop.door)
  if path.size()<2:continue
  r.unseat();r.start(path);e.state="early_home_walk";boarded.erase(id)
  child_drop_count+=1;board_at=now+1.2
  return
 child_drop_index+=1;phase="inbound"
func _early_home_walks(dt:float,eye:Vector3)->void:
 for id:String in riders.keys():
  var e:Dictionary=riders[id]
  if e.state!="early_home_walk":continue
  e.r.step(dt,eye)
  if e.r.arrived:
   _handoff(e.r,true);riders.erase(id);homecomings+=1
func _finish_shift()->void:
 phase="idle";_cease(DRIVER)
 # A watched parked bus remains physically present, but the driver has
 # finished duty. Removing its seated rig prevents duplicate identities
 # when the ordinary resident schedule resumes.
 if is_instance_valid(car) and is_instance_valid(car.skin.driver):
  car.skin.driver.queue_free();car.skin.driver=null
func _fallback(r:RefCounted,home:bool)->void:
 # A missed ride is not a completed journey. Keep any actual visible child
 # body at its true position and return ownership to the normal schedule.
 r.unseat();_cease(r.id);d.taxi_visits.erase(r.id)
 if is_instance_valid(r.body):
  var a:CharacterBody3D=r.body
  for meta:StringName in [&"planar_trip",&"street_trip"]:
   if a.has_meta(meta):a.remove_meta(meta)
  var site: String="home_%d"%int(r.p.address) if home else "panj_school"
  a.site=site;a.set_meta(&"site",site);a.reassign("departure",PackedVector3Array([a.global_position]));d.walkers[r.id]=a;r.body=null
func _handoff(r:RefCounted,home:bool)->void:
 var site: String="home_%d"%int(r.p.address) if home else "panj_school"
 if home:d.taxi_visits.erase(r.id)
 else:d.taxi_visits[r.id]=site
 _cease(r.id)
 if is_instance_valid(r.body):
  var actor:CharacterBody3D=r.body
  for meta:StringName in [&"planar_trip",&"street_trip"]:
   if actor.has_meta(meta):actor.remove_meta(meta)
  actor.site=site;actor.set_meta(&"site",site)
  actor.reassign("arrival",PackedVector3Array([actor.global_position]));d.walkers[r.id]=actor;r.body=null
func _reclaim(r:RefCounted)->bool:
 if not _available(r.id):return false
 var path:=_path(r.p,false,r.slot);path.reverse()
 if path.size()<2:return false
 if d.walkers.has(r.id):
  var a:CharacterBody3D=d.walkers[r.id]
  if is_instance_valid(a):
   var q:=a.global_position
   if Vector2(q.x-path[0].x,q.z-path[0].z).length()>25.:return false
   d.walkers.erase(r.id);d.taxi_claims[r.id]=true;claimed[r.id]=true;r.body=a
   r.start(path);r.position=q;a.retiring=false;a.follow_once(PackedVector3Array([path[0],path[1]]));return true
 if not _lease(r.id):return false
 r.start(path);return true
func tick(dt:float,now:float,eye:Vector3)->void:
 current_minute=now
 var m:=fposmod(now,1440.);scan-=dt;var poll:=scan<=0.
 if poll:
  scan=.22
  _admit(now,m)
  if phase=="home_pickup" and m<LAST_DEPARTURE:
   for i in PUPILS.size():_spawn_pupil(PUPILS[i],i,true)
  if phase!="idle":_maybe_car(eye)
  for id:String in boarded:
   if riders.has(id):riders[id].r.seat_on(car)
 _early_home_walks(dt,eye)
 if phase=="idle":
  # A parked body stays present while the observer can see it. Retire
  # only after streaming out of the actual camera/vehicle neighborhood.
  if is_instance_valid(car) and eye.distance_to(car.body.global_position)>240. and not reg._visible(car.body.global_position,profile):_unload_car()
  return
 if phase=="home_pickup":
  _step_board(now,eye,dt,true)
  if poll and (m>=TARGET_DEPARTURE and boarded.size()==riders.size() and not boarded.is_empty() or m>=LAST_DEPARTURE):_depart(now,true)
 elif phase=="outbound":
  if _drive(dt,eye,track.market):_drop(now,false)
 elif phase=="class_wait":
  for id:String in riders.keys():
   var e:Dictionary=riders[id];var r:RefCounted=e.r
   if e.state=="school_walk":
    r.step(dt,eye)
    if r.arrived:
     _handoff(r,false);e.state="class";school_arrivals+=1
     if m<465.:dropped_before_bell+=1
   if poll and now>=school_ready_at and e.state=="class":
    if _reclaim(r):e.state="to_stop"
  if now>=school_ready_at:
   _step_board(now,eye,dt,false)
   # Delayed children keep their school-side whereabouts; the bus does
   # not leave until the same actual roster is aboard, never strands them.
   if poll and not boarded.is_empty() and boarded.size()==riders.size():_depart(now,false)
   elif poll and now>=maxf(day*1440.+RETURN_LATEST,school_ready_at+65.):
    # Bounded wait. A genuinely blocked/missed passenger returns through
    # ordinary resident commute, rather than vanishing or freezing the bus.
    for id:String in riders.keys():
     if boarded.has(id):continue
     var missed:RefCounted=riders[id].r;_fallback(missed,false);riders.erase(id);late_riders+=1
    _depart(now,false)
 elif phase=="inbound":
  if child_drop_index<track.child_drop_stops.size():
   if _drive(dt,eye,float(track.child_drop_stops[child_drop_index].station)):
    phase="child_drop_wait";board_at=now+1.2
    if is_instance_valid(car):car.speed=0.
  elif _drive(dt,eye,track.limit_m):_drop(now,true)
 elif phase=="child_drop_wait":
  _drop_near_homes(now)
 elif phase=="home_walk":
  for id:String in riders.keys():
   var e:Dictionary=riders[id]
   if e.state!="home_walk":continue
   e.r.step(dt,eye)
   if e.r.arrived:
    _handoff(e.r,true);riders.erase(id);homecomings+=1
  if riders.is_empty():
   _finish_shift()
   # The same mapped home lay-by (first/last poses) is retained. No second
   # visible bus pops up at a different school stop.
   if is_instance_valid(car):
    car.s=0.;car.speed=0.;car.hold_time=0.
   station=0.
func claims_resident(id:String)->bool:
 # The sedan service asks the actual active controller, not a permanent
 # data-only exclusion. A missed/aborted pupil can resume ordinary travel.
 if claimed.has(id) or riders.has(id) or phase=="home_pickup" and id in PUPILS:return true
 # Ordinary sedan demand opens at 05:45, before the minibus's 06:20
 # pickup. Reserve the six upcoming pupils and actual adult driver only
 # while this real controller is ready and today's school run is pending.
 # Without this short reservation a general taxi can seize the same child
 # forty minutes before the bus, causing duplicate or missing transport.
 var today:=floori(current_minute/1440.)
 var m:=fposmod(current_minute,1440.)
 return phase=="idle" and day!=today and is_instance_valid(d) and track!=null and not profile.is_empty() and Calendar.school_open(floori(current_minute)) and m>=340. and m<START_PICKUP and _available(DRIVER) and (id==DRIVER or id in PUPILS)
func snapshot()->Dictionary:
 return {"day":day,"phase":phase,"station":station,"boarded":boarded.duplicate(),"riders":riders.size(),"dispatched":dispatched,"school_arrivals":school_arrivals,"returned":homecomings,"actual_boardings":actual_boardings,"before_bell":dropped_before_bell,"return_boarded":return_boarded,"return_ready_at":school_ready_at,"near_home_drops":child_drop_count,"late_riders":late_riders,"live":is_instance_valid(car),"mount_attempts":mount_attempts,"mount_rejections":mount_rejections,"visibility_holds":visibility_holds}
func _exit_tree()->void:
 for e:Dictionary in riders.values():e.r.retire()
 if is_instance_valid(d):
  for id:String in claimed.keys():_cease(id)
  for id:String in riders:d.taxi_visits.erase(id)
 _unload_car()
