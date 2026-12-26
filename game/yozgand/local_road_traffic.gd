extends Node
const Owners:=preload("res://game/people/private_car_owners.gd")
const RoadVehicles:=preload("res://game/yozgand/road_vehicle_catalog.gd")
## Local civilian travel on source-mapped lanes; stock regional timetable,
## owned cars and city service routes retain their own identities.
const PATHS=preload("res://game/yozgand/local_traffic_paths.json")
const Track=preload("res://game/yozgand/local_traffic_track.gd")
const Car=preload("res://game/yozgand/regional_traffic_car.gd")
const Times=preload("res://game/yozgand/regional_traffic_day.gd")
const Sight=preload("res://game/yozgand/regional_traffic_visibility.gd")
const IN_M:=108.
const OUT_M:=165.
const FAR_M:=205.
const DAY:=1440.
const VILLAGE_DAY_CAP:=3
const PANJ_DAY_CAP:=4
const SECOND_ID_DELTA:=10003
const SECOND_MIN_M:=420.
const FOUR_CAR_MIN_M:=1100.
var visit:CanvasLayer
var world:Node3D
var clock:RefCounted
var parent_road:Node
var registry:Dictionary={}
var live:Dictionary={}
# Index the new household tracks once, not all 196 legs per admission scan.
const CELL_M:=192.
var _house_cells:Dictionary={}
var _commuter_ids:Array[int]=[]
func _cell(p:Vector2)->Vector2i:return Vector2i(floori(p.x/CELL_M),floori(p.y/CELL_M))
func _index_leg(id:int,bounds:Rect2)->void:
 var region:=bounds.grow(Sight.FORWARD_IN);var a:=_cell(region.position);var b:=_cell(region.end)
 for x in range(a.x,b.x+1):
  for y in range(a.y,b.y+1):
   var k:=Vector2i(x,y)
   if not _house_cells.has(k):_house_cells[k]=[]
   _house_cells[k].append(id)
var _timeline:Dictionary={}
var _owner_delays:Dictionary={}
var _owner_finished:Dictionary={}
var _owner_days:Dictionary={}
const TERMINAL_KEEP_M:=88.
const TERMINAL_DWELL_S:=12.
var _build:=0
var _scan:=0.
var peak_live:=0
var materializations:=0
var rejected_visibility:=0
var rejections_near:=0
func setup(reg:Node)->void:
 parent_road=reg;visit=reg.visit;world=reg.world;clock=reg.clock
func solo_pullaside()->RefCounted:return parent_road.pull_aside
func road_space()->PhysicsDirectSpaceState3D:return world.get_world_3d().direct_space_state
func now()->float:return float(clock.START)+clock.elapsed
func routes_ready()->bool:return _build>=PATHS.data.tracks.size()
func _advance_registry()->void:
 var data:Array=PATHS.data.tracks
 if _build>=data.size():return
 var row:Dictionary=data[_build];var track:=Track.new();track.setup(world,row)
 if track.limit_m>60.:
  var id:=1000000+_build
  var item:={"zone":row.zone,"track":track,"loop":row.loop,"roads":row.roads,"primary":id}
  registry[id]=item;_commuter_ids.append(id)
  # Inactive intervals at depots, not randomly regenerated positions.
  var phase:=fposmod(float((_build+3)*173),track.limit_m)
  _timeline[id]={"anchor":0.,"s":phase}
  # Different driver, same road and same trip period. Half-cycle offset
  # gives real headway without accumulating virtual cars or duplicating rails.
  if track.limit_m>=SECOND_MIN_M:
   var period:float=track.seconds+(0. if track.loop else 30.+float(id%23))
   var fractions:Array=[.5,.25,.75] if track.limit_m>=FOUR_CAR_MIN_M else [.5]
   for j in fractions.size():
    var extra:=id+SECOND_ID_DELTA*(j+1)
    registry[extra]=item;_commuter_ids.append(extra)
    _timeline[extra]={"anchor":0.,"s":phase+float(fractions[j])*period*track.cruise}
 # Both directions use their actual mapped street. No new active-car budget.
 for leg:Dictionary in Owners.entries(_build,row):
  var journey:=Track.new();journey.setup(world,leg)
  var oid:int=leg.id
  _index_leg(oid,journey.bounds)
  registry[oid]={"zone":leg.zone,"track":journey,"loop":false,"roads":leg.roads,"primary":oid,"owner":leg.owner,"departure":leg.departure,"returning":leg.returning}
 _build+=1
func _virtual(id:int,at:float)->float:
 var item:Dictionary=registry[id];var t:RefCounted=item.track;var row:Dictionary
 if item.has("owner"):
  var day:=floori(at/DAY)
  if _owner_finished.get(id,-99999)==day:return -1.
  var delay_row:Array=_owner_delays.get(id,[])
  var delay:float=delay_row[1] if delay_row.size()==2 and delay_row[0]==day else 0.
  var elapsed:=fposmod(at,DAY)-float(item.departure)-delay
  return elapsed*t.cruise if elapsed>=0. and elapsed<t.seconds else -1.
 row=_timeline[id]
 var age:float=maxf(0.,at-float(row.anchor))
 var progression:float=row.s/t.cruise+age
 if t.loop:return fposmod(progression,t.seconds)*t.cruise
 var phase:=fposmod(progression,t.seconds+30.+float(int(item.primary)%23))
 return phase*t.cruise if phase<t.seconds else -1.
func logical_station(id:int)->float:
 if live.has(id):return live[id].s
 return _virtual(id,now()) if registry.has(id) else -1.
func _release(id:int)->void:
 var car:RefCounted=live[id];var t:RefCounted=registry[id].track
 # Preserve actual delayed station on leaving the physics bubble; a tracked
 # driver never jumps ahead to catch up with its nominal timetable.
 if registry[id].has("owner"):
  var d:int=_owner_days.get(id,floori(now()/DAY))
  var dep:=float(registry[id].departure)
  if car.hold_time>0.:_owner_finished[id]=d
  else:_owner_delays[id]=[d,maxf(0.,now()-float(d)*DAY-dep-car.s/t.cruise)]
  # Keep a genuinely delayed outbound trip + shop dwell ahead of the return.
  if not registry[id].returning:
   var lost:=maxf(0.,now()-float(d)*DAY-dep-car.s/t.cruise)
   if lost>0.:_owner_delays[id+1]=[d,lost]
  var civil:=parent_road.get_node_or_null("SchoolMarketTaxis")
  if is_instance_valid(civil) and is_instance_valid(civil.d):civil._cease(registry[id].owner)
 else:
  _timeline[id].anchor=now();_timeline[id].s=car.s
 # A sibling driving this very strip still uses its sampled heights.
 var keep:=false
 for other:int in live:
  if other!=id and registry[other].track==t:keep=true;break
 if not keep:t.heights.clear()
 car.release();live.erase(id)
func _physics_process(dt:float)->void:
 if not is_instance_valid(visit) or not visit.active() or visit._app_paused or not visit._app_focused or visit.visit_controls.menu_open:return
 if not parent_road.route.ready:return
 _advance_registry()
 _scan-=dt
 if _scan<=0.:
  _scan=.43;_refresh()
 for id:int in live:live[id].tick(dt)
func _refresh()->void:
 if visit.fleet.visual==null:return
 var focus:Vector3=visit.visitor.global_position
 var here:=Vector2(focus.x,focus.z)
 for id:int in live.keys():
  var car:RefCounted=live[id];var at:Vector3=car.body.global_position;var d:=at.distance_squared_to(focus)
  # Never evict a nearby vehicle because quota changed, camera turned, its
  # schedule ended, or it rounded a corner. A followed car keeps the same body.
  var terminal_far:bool=car.hold_time>TERMINAL_DWELL_S and d>TERMINAL_KEEP_M*TERMINAL_KEEP_M
  var warm:bool=not terminal_far and d>OUT_M*OUT_M and d<=Sight.FORWARD_OUT*Sight.FORWARD_OUT and Sight.beyond_visible_ahead(visit,world,at)
  if not warm and (d>FAR_M*FAR_M or (d>OUT_M*OUT_M or terminal_far) and not Sight.observed(visit,world,at,car.spec.get("traffic_profile",{}))):
   _release(id);continue
 parent_road.refresh_visual_tier()
 if live.size()>=PANJ_DAY_CAP:return
 var night:bool=fposmod(now(),DAY)<330. or fposmod(now(),DAY)>1250.
 var choices:Array=[]
 var region_ids:Array=_commuter_ids.duplicate();region_ids.append_array(_house_cells.get(_cell(here),[]))
 for id:int in region_ids:
  if live.has(id):continue
  var item:Dictionary=registry[id];var t:RefCounted=item.track
  if not t.bounds.grow(Sight.FORWARD_IN).has_point(here):continue
  # New slots are daylight admissions only: no nearby driver is culled when
  # the day ends. Narrow lanes retain the same spacing and hull guards.
  var limit:=1 if night else (PANJ_DAY_CAP if item.zone=="panj" else VILLAGE_DAY_CAP)
  if not night and t.limit_m<180.:limit=mini(limit,2)
  if live.size()>=limit:continue
  if night and (id!=int(item.primary) or posmod(id,3)!=0):continue
  if item.has("owner") and live.has(id-1 if item.returning else id+1):continue
  var s:=_virtual(id,now())
  if s<0. or not t.loop and (s<7. or t.limit_m-s<16.):continue
  var flat:Vector2=t.flat(s);var g:=here.distance_squared_to(flat)
  if g>Sight.FORWARD_IN*Sight.FORWARD_IN:continue
  if g<27.*27.:rejections_near+=1;continue
  var at:Vector3=t.point(s)
  if g>IN_M*IN_M and not Sight.beyond_visible_ahead(visit,world,at):continue
  var spec:=RoadVehicles.spec_for(Times.PRESETS[posmod(id,Times.PRESETS.size())],id,0,item.zone)
  if item.has("owner"):spec=Owners.appearance(item.owner,spec)
  if Sight.observed(visit,world,at,spec.get("traffic_profile",{})):rejected_visibility+=1;continue
  if not _space_between(at):continue
  choices.append([g,id,s,spec])
 choices.sort_custom(func(a:Array,b:Array)->bool:return a[1]<b[1] if a[0]==b[0] else a[0]<b[0])
 for candidate:Array in choices:
  var id:int=candidate[1];var t:RefCounted=registry[id].track
  var spec:Dictionary=candidate[3]
  var own:String=registry[id].get("owner","")
  var civil:=parent_road.get_node_or_null("SchoolMarketTaxis")
  if own.is_empty():spec.driver_id="local_commuter_"+str(id)
  elif not is_instance_valid(civil) or not is_instance_valid(civil.d) or not civil._ensure_lease(own):continue
  if not own.is_empty() and civil.d.home_life.by_resident.has(own):
   spec.household_driver=civil.d.home_life.person(civil.d.home_life.by_resident[own])
  var car:=Car.new()
  var row:={"id":id,"direction":0,"station":candidate[2],"depart":floori(now()-candidate[2]/t.cruise)}
  if car.mount(self,row,t,spec):
   if not own.is_empty():
    _owner_days[id]=floori(now()/DAY);car.body.set_meta(&"private_owner",own)
   live[id]=car;materializations+=1;peak_live=maxi(peak_live,live.size());break
  elif not own.is_empty():civil._cease(own)
func _space_between(at:Vector3)->bool:
 for group:Dictionary in [live,parent_road.live]:
  for key in group:
   if group[key].body.global_position.distance_squared_to(at)<32.*32.:return false
 for car in visit.fleet.cars:
  if is_instance_valid(car) and car.global_position.distance_squared_to(at)<18.*18.:return false
 var taxi:Node=world.get_node_or_null("PanjMarketTaxi")
 if is_instance_valid(taxi):
  if is_instance_valid(taxi.body) and taxi.body.global_position.distance_squared_to(at)<25.*25.:return false
  var service:Node=taxi.get_node_or_null("PanjServiceTraffic")
  if is_instance_valid(service):
   for key in service.cars:
    if service.cars[key].body.global_position.distance_squared_to(at)<25.*25.:return false
 return true
func _exit_tree()->void:
 for id:int in live:live[id].release()
 live.clear()
