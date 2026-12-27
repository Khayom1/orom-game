extends Node3D
## Anchored game residents, independent of the existing market/taxi workers.
## A timetable does not make 159 full rigs run. Far/unbuilt destinations have
## no nodes, walkers use actual collider support, lessons use 24 measured chairs.
const Calendar:=preload("res://game/people/district_schedule.gd")
const Actor:=preload("res://game/people/district_actor.gd")
const Pool:=preload("res://game/people/people_art.gd")
const Room:=preload("res://game/people/school_room.gd")
const Speech:=preload("res://game/people/people_speech.gd")
const Civic:=preload("res://game/yozgand/civic.json")
const Houses:=preload("res://world/yozgand/family_sites.json")
const IN_M:=39.
const OUT_M:=53.
const WALKERS:=7
const INTERVAL:=.29
var session:CanvasLayer
var land:Node3D
var player:CharacterBody3D
var clock_source:Callable
var home_life:=preload("res://game/people/facade_home_life.gd").new()
var street:=preload("res://game/people/street_journeys.gd").new()
var rows:={}
var duties:={}
var landmarks:={}
var landmark_cells:={}
const LANDMARK_CELL:=64.
var walkers:={}
# Canonical identity leases held by the visible school-to-Panj service.
var taxi_claims:Dictionary={}
var taxi_visits:Dictionary={}
var ground_cache:={}
var stamp:=-1
var sites_epoch:=0
var cached_epoch:=-1
var step:=0.
var pool:=Pool.new()
var village_motion:=preload("res://game/people/village_passage.gd").new()
var village_school:Node3D
var village:=preload("res://game/people/village_workday.gd").new()
var passage:=preload("res://game/people/school_passage.gd").new()
var classroom:Node3D
var speech:Node
var last_candidates:=0
var bodies_mounted:=0
var _next_birth:Dictionary={}
var _shape:=CapsuleShape3D.new()
var _panj_seen:=false
var frozen:=false
var _swaps:=0
var _pool_time:=0.
var _pool_poll:=0.
func setup(s:CanvasLayer,clock:Callable)->void:
	session=s;land=s.world;player=s.visitor;clock_source=clock
	home_life.setup();street.setup(home_life)
	_shape.height=1.73;_shape.radius=.28
	for entry:Dictionary in Calendar.PEOPLE.data:rows[entry.id]=entry
	rows[Calendar.RECEPTION.id]=Calendar.RECEPTION
	for entry:Dictionary in Civic.data:
		var p:=Vector2(entry.gate[0],entry.gate[1]);var q:=Vector2(entry.join[0],entry.join[1])
		landmarks["y_"+String(entry.id)]=[Vector3(p.x,0,p.y),Vector3(q.x,0,q.y)]
	for h:Dictionary in Houses.data.placements:
		var p:=Vector2(h.gate_xz[0],h.gate_xz[1]);var q:=Vector2(h.road_join_xz[0],h.road_join_xz[1])
		landmarks["home_%d"%int(h.address)]=[Vector3(p.x,0,p.y),Vector3(q.x,0,q.y)]
	for h:Dictionary in street.WEST.data.sites:
		var g:Array=h.gate_xz;var j:Array=h.road_edge_xz
		landmarks["home_%d"%int(h.address)]=[Vector3(g[0],0,g[1]),Vector3(j[0],0,j[1])]
	_reindex_landmarks()
	village_school=preload("res://game/people/village_classroom.gd").new();village_school.name="SharedVillageCatchment";add_child(village_school)
	speech=Speech.new();speech.name="LocalConversation";add_child(speech);speech.setup(self)
func _anchors()->void:
	var town:Node3D=land.get("panj")
	if not is_instance_valid(town) or not town.built or _panj_seen:return
	for tag:String in ["school","shop","public_reception","hospital","bazaar","pharmacy"]:
		var site:Node3D=town.art.get(tag);if not site:continue
		var key:="panj_reception" if tag=="public_reception" else "panj_"+tag
		var gate:Vector3=town.gates[tag]
		var dir:=gate-site.global_position;dir.y=0.;dir=dir.normalized()
		landmarks[key]=[gate,gate+dir*5.4]
		if tag=="school":
			classroom=Room.new();classroom.name="PanjClassroom";add_child(classroom);classroom.configure(site,pool)
	_reindex_landmarks()
	_panj_seen=true;sites_epoch+=1
# Only the setup and Panj streaming paths insert anchors. The narrow phase
# is the original strict horizontal test; these tags are used for membership,
# not actor order. Do not quantize the player's position or throttle updates.
func _reindex_landmarks()->void:
	landmark_cells.clear()
	for tag:String in landmarks:
		var p:Vector3=landmarks[tag][0]
		var k:=Vector2i(floori(p.x/LANDMARK_CELL),floori(p.z/LANDMARK_CELL))
		if not landmark_cells.has(k):landmark_cells[k]=[]
		landmark_cells[k].append(tag)
func _near_landmarks(here:Vector3)->Dictionary:
	var near:={}
	const R:=OUT_M+15.
	for j in range(floori((here.z-R)/LANDMARK_CELL),floori((here.z+R)/LANDMARK_CELL)+1):
		for i in range(floori((here.x-R)/LANDMARK_CELL),floori((here.x+R)/LANDMARK_CELL)+1):
			var k:=Vector2i(i,j)
			if not landmark_cells.has(k):continue
			for tag:String in landmark_cells[k]:
				var c:Vector3=landmarks[tag][0]
				if Vector2(c.x-here.x,c.z-here.z).length_squared()<R*R:near[tag]=true
	return near
func foot(p:Vector3,keep_static:bool=true)->Vector3:
	var k:=Vector2i(roundi(p.x*80.),roundi(p.z*80.))
	if ground_cache.has(k):return ground_cache[k]
	var y:float=land.visit_floor_at(p.x,p.z)
	var v:=Vector3(p.x,y,p.z)
	if not land.valid_visit_position(v):return Vector3.INF
	var q:=PhysicsRayQueryParameters3D.create(v+Vector3.UP*.70,v-Vector3.UP*.75,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.normal.y<.79 or absf(float(hit.position.y)-y)>.45:return Vector3.INF
	var out:Vector3=hit.position
	if keep_static:ground_cache[k]=out
	return out
func free_at(v:Vector3)->bool:
	if not v.is_finite():return false
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=_shape;q.collision_mask=1|2|4|16
	q.transform=Transform3D(Basis.IDENTITY,v+Vector3.UP*.908)
	return get_world_3d().direct_space_state.intersect_shape(q,1).is_empty()
func _route(p:Dictionary,d:Dictionary)->PackedVector3Array:
	return preload("res://game/people/work_station_paths.gd").route(self,p,d)
func _work_focus(p:Dictionary,d:Dictionary)->Vector3:
	return preload("res://game/people/work_station_paths.gd").focus(self,p,d)
func _physics_process(dt:float)->void:
	if not is_instance_valid(player) or not clock_source.is_valid():return
	var enabled:bool=session.active() and not session.visit_controls.menu_open and not session._app_paused and session._app_focused
	if not enabled:
		if not frozen:
			for a:CharacterBody3D in walkers.values():a.set_physics_process(false)
			speech.pause();frozen=true
		return
	if frozen:
		for a:CharacterBody3D in walkers.values():a.set_physics_process(true)
		frozen=false
	_pool_time+=dt;step-=dt;if step>0.:return
	step=INTERVAL;village.index(self);_anchors()
	if not village_school.bound and village_school.bind(land,pool):sites_epoch+=1
	var minute:=floori(float(clock_source.call()));if minute<0:return
	if minute!=stamp or cached_epoch!=sites_epoch:
		stamp=minute;cached_epoch=sites_epoch;duties.clear()
		for p:Dictionary in rows.values():
			if not home_life.live.has(p.id) and not street.is_house.has(p.id):duties[p.id]=village_school.duty(p,village.plan(p,Calendar.at(p,stamp),stamp),stamp)
	var here:=player.global_position;var available:=_near_landmarks(here)
	# A school/shift rider whose first taxi has delivered them remains in
	# Panj until physically collected. The base timetable cannot put them
	# outside their village house before they have a ride back.
	for pid:String in taxi_visits:
		if duties.has(pid) and duties[pid].site!=taxi_visits[pid]:
			duties[pid]={"site":taxi_visits[pid],"activity":"return_wait","lane":int(rows[pid].rank)}
	var class_rows:=[];var candidates:=[];var commutes:=[];street.day(stamp)
	for p:Dictionary in rows.values():
		if home_life.live.has(p.id) or street.is_house.has(p.id):continue
		var d:Dictionary=duties[p.id];if taxi_claims.has(p.id):continue
		if d.activity=="journey" and not taxi_visits.has(p.id) and not walkers.has(p.id) and not passage.queued.has(p.id) and not passage.trip.has(p.id) and not village_motion.trips.has(p.id) and not village_motion.seated.has(p.id):
			var c:=street.offer(self,p,d,stamp,here)
			if not c.is_empty():commutes.append(c)
		if not available.has(d.site):continue
		if village_motion.seated.has(p.id) or village_motion.trips.has(p.id):continue
		if village_school.bound and village_school.presentation.has(p.id) and d.site=="y_school":continue
		if d.activity in ["village_lesson","village_study_break"]:continue
		if d.activity in ["class","class_break"]:
			class_rows.append(p);continue
		var gap:float
		# y is filled from the real terrain for village anchors.
		var c:Vector3=landmarks[d.site][0]
		gap=Vector2(c.x-here.x,c.z-here.z).length_squared()
		if gap<IN_M*IN_M:candidates.append([gap+float(posmod(String(p.id).hash(),300))*.002, p.id])
	candidates.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	last_candidates=candidates.size()
	passage.pre(self,class_rows)
	var near_village:bool=village_school.bound and here.distance_squared_to(village_school.school.to_global(Vector3(-20.64,.095,-1.15)))<46.*46.
	village_motion.tick(self,village_school,stamp,near_village,INTERVAL)
	# The two nearest school walkers may use their real authored close mesh,
	# as seated pupils do. Reuse the district's single swap per update.
	var close_ids:={};var close_count:=0
	if not village_motion.trips.is_empty():
		var near_ranks:=[]
		for pid:String in village_motion.trips:
			if not walkers.has(pid):continue
			var v:CharacterBody3D=walkers[pid];var cost:=v.global_position.distance_squared_to(here)
			if v.is_near:close_count+=1
			if cost<(13.*13. if v.is_near else 9.*9.):near_ranks.append([cost,pid])
		near_ranks.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
		for i in mini(2,near_ranks.size()):close_ids[near_ranks[i][1]]=true
	for id:String in walkers.keys():
		if home_life.live.has(id):continue
		var actor:CharacterBody3D=walkers[id];var d:Dictionary=duties.get(id,{"site":"","activity":"indoors"})
		if street.live.has(id):
			street.update(self,id,d,here);continue
		if actor.global_position.distance_squared_to(here)>OUT_M*OUT_M and not stream_visible(actor.global_position):
			_remove(id);continue
		if village_motion.trips.has(id):
			if not actor.seated_transit and _swaps==0 and actor.is_near!=close_ids.has(id) and (actor.is_near or close_count<2):
				if actor.update_art(close_ids.has(id)):_swaps=1
			continue
		if passage.trip.has(id):continue
		if actor.site!=d.site or d.activity in ["class","class_break"]:
			# Visible shifts end by returning to the threshold. Once the viewer
			# looks away the seat may take ownership; never teleport this body.
			if not actor.retiring:
				actor.retiring=true;actor.rest_look=Vector3.INF
				actor.reassign("departure",PackedVector3Array([actor.road[0]]))
			if not _watched(actor.global_position) and here.distance_squared_to(actor.global_position)>6.25:_remove(id)
		elif actor.activity!=d.activity or actor.retiring:
			actor.retiring=false;actor.reassign(d.activity,_route(rows[id],d));actor.rest_look=_work_focus(rows[id],d)
		else:
			var needs_near:=actor.global_position.distance_squared_to(here)<(13.*13. if actor.is_near else 9.*9.)
			if actor.is_near!=needs_near and _swaps==0:
				if actor.update_art(needs_near):_swaps=1
	_swaps=0
	if walkers.size()>=WALKERS:
		# A compact town has overlapping stream radii. Retain watched nearby
		# pedestrians but don't let seven distant bystanders starve a next-door
		# reception desk. Prefer a retiree or, otherwise, an off-screen walker.
		for pick:Array in candidates:
			if walkers.has(pick[1]):continue
			var best:="";var worst:=maxf(float(pick[0])+9.*9.,17.*17.)
			for id:String in walkers:
				var old:CharacterBody3D=walkers[id]
				if street.live.has(id) or home_life.live.has(id) or passage.trip.has(id) or village_motion.trips.has(id):continue
				var cost:=old.global_position.distance_squared_to(here)
				if cost>worst and not stream_visible(old.global_position):
					best=id;worst=cost
			if not best.is_empty():_remove(best)
			break
	street.walks.collect(self,street,here,stamp,commutes)
	var mounted_trip:=false
	if walkers.size()<WALKERS and street.live.size()<street.CAP:
		# Reserve the finite active skins first for a real route that will
		# naturally come into view, not a nearer walker moving behind a wall.
		# This never changes a person's time, destination, or actual birth.
		var eye:=get_viewport().get_camera_3d()
		if is_instance_valid(eye):
			for c:Dictionary in commutes:
				var path:PackedVector3Array=c.path
				for i in [mini(5,path.size()-1),mini(10,path.size()-1),mini(17,path.size()-1)]:
					var pt:=path[i];pt.y=here.y+1.
					if eye.is_position_in_frustum(pt):
						c.cost=float(c.cost)*.55;break
		commutes.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return float(a.cost)<float(b.cost))
		var route_probes:=0
		for c:Dictionary in commutes:
			if _pool_time<float(_next_birth.get(c.id,-1.)):continue
			if route_probes>=4:break
			route_probes+=1;_next_birth[c.id]=_pool_time+.9+float(posmod(String(c.id).hash(),9))*.08
			var row:Dictionary=home_life.person(c.h) if c.has("h") else rows[c.id]
			if street.mount(self,row,c):mounted_trip=true;break
	if walkers.size()<WALKERS and not mounted_trip:
		var probes:=0
		for pick:Array in candidates:
			var id:String=pick[1];if walkers.has(id) or passage.queued.has(id):continue
			if _pool_time<float(_next_birth.get(id,-1.)):continue
			var p:Dictionary=rows[id];var d:Dictionary=duties[id]
			if probes>=4:break
			probes+=1;_next_birth[id]=_pool_time+.84+float(posmod(id.hash(),7))*.09
			if not pool.get_scene(p.art,false):continue
			var path:=_route(p,d);if path.is_empty():continue
			var feet:=Vector3.INF
			for at:Vector3 in path:
				if not stream_visible(at) and free_at(at):feet=at;break
			if not feet.is_finite():continue
			var a:=Actor.new();a.setup(p,d.site,d.activity,path,pool)
			a.position=to_local(feet+Vector3.UP*.035);add_child(a);walkers[id]=a;a.update_art(false)
			a.rest_look=_work_focus(p,d)
			bodies_mounted+=1;break
	home_life.tick(self,stamp,INTERVAL)
	if near_village:
		village_school.room.set_observer(here)
		var village_seated:=[]
		for id:String in village_motion.seated:village_seated.append(village_school.presentation[id])
		village_school.room.draw_class(village_seated,walkers,stamp)
	elif village_school.bound and village_school.room.seated_count>0:village_school.room.release()
	if is_instance_valid(classroom):
		if player.global_position.distance_to(classroom.global_position)<42.:
			classroom.set_observer(player.global_position)
			classroom.draw_class(class_rows,walkers,stamp)
		else:classroom.release()
	_pool_poll+=INTERVAL
	if _pool_poll>=1.:
		_pool_poll=0.;var used:={}
		for a:CharacterBody3D in walkers.values():
			if a.is_near:used[a.person.art]=true
		for current:Node3D in present_classrooms():
			for a:Node3D in current.near_seats.values():used[a.p.art]=true
		pool.discard_stale(used,_pool_time)
	speech.poll()
func present_classrooms()->Array:
	var result:Array=[]
	if is_instance_valid(classroom) and classroom.seated_count>0:result.append(classroom)
	if is_instance_valid(village_school) and village_school.bound and village_school.room.seated_count>0:result.append(village_school.room)
	return result
func room_for(id:String)->Node3D:
	for current:Node3D in present_classrooms():
		if current.seated.has(id):return current
	return null
# Broad shoulder/head/feet witnesses in the game camera AND active phone lens.
# A wall legitimately hides a whole actor; never mistake frustum alone for LOS.
func stream_visible(at:Vector3)->bool:
	var cams:Array[Camera3D]=[]
	var main:=get_viewport().get_camera_3d()
	if is_instance_valid(main):cams.append(main)
	var handset:Node=session.get("handset") if is_instance_valid(session) else null
	var phone:Node=handset.get("phone") if is_instance_valid(handset) else null
	if is_instance_valid(phone):
		var lens:Camera3D=phone.get("lens");var viewport:SubViewport=phone.get("camera_viewport")
		if is_instance_valid(lens) and is_instance_valid(viewport) and viewport.render_target_update_mode!=SubViewport.UPDATE_DISABLED:cams.append(lens)
	for cam:Camera3D in cams:
		var right:=cam.global_basis.x*.32
		for offset:Vector3 in [Vector3.UP*1.72,Vector3.UP*.16,Vector3.UP*.96+right,Vector3.UP*.96-right,Vector3.UP*1.45+right,Vector3.UP*1.45-right]:
			var dest:=at+offset
			if not cam.is_position_in_frustum(dest):continue
			var q:=PhysicsRayQueryParameters3D.create(cam.global_position,dest,1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():return true
	return false
func _watched(at:Vector3)->bool:
	var cam:=get_viewport().get_camera_3d()
	return is_instance_valid(cam) and (cam.is_position_in_frustum(at+Vector3.UP*1.) or cam.is_position_in_frustum(at))
func _remove(id:String)->void:
	var a:CharacterBody3D=walkers[id];walkers.erase(id);street.forget(self,id);a.queue_free()
	if home_life.live.has(id):home_life.forget(self,id)
func sample_state()->Dictionary:
	var live:={}
	for id:String in walkers:
		var a:CharacterBody3D=walkers[id]
		live[id]={"site":a.site,"activity":a.activity,"position":a.global_position,"facing":a.y_face}
	return {"minute":stamp,"residents":live,"seats":classroom.seated.duplicate() if is_instance_valid(classroom) else {}}
