extends RefCounted
## Near-campus handoffs use the existing 21 person identities and the school's
## physical corridor, paired desks, and entry ramp. No new collision layer.
const Actor = preload("res://game/people/district_actor.gd")
const FIRST := 415 # 06:55; pupils trickle in before the 08:00 lesson
const BELL := 720
const LAST := 850
const LIMIT := 4
var seated := {}
var trips := {}
var routed_after_gate := {}
var arrived := {}
var left := {}
var last_stamp := -1
var populated := false
var handoffs_in := 0
var handoffs_out := 0
var pulse := 0.
var last_launch := -99.
var _routes := {}
var _ordered:Array=[]
var verge:=preload("res://game/people/village_home_verge.gd").new()
var crossed:=0
var extension:=preload("village_route_follower.gd").new()
func clear(d:Node3D)->void:
	for id:String in trips.keys():
		if d.walkers.has(id):d._remove(id)
	trips.clear();routed_after_gate.clear();seated.clear();left.clear();arrived.clear()
	verge.clear();extension.clear();populated=false;last_stamp=-1;pulse=0.;last_launch=-99.

func _rank(p:Dictionary)->int:
	var slot:=int(p.seat)
	return (slot*2 if slot<12 else (slot-12)*2+1) # interleave the two rooms

func route(d:Node3D,c:Node3D,p:Dictionary)->PackedVector3Array:
	var key:=int(p.seat)
	if _routes.has(key):return _routes[key]
	var slot:=key%12;var low:=key<12
	var cpos:Array=c.positions[key]
	var entry_z:float=-4.18 if low else 1.90
	var cross_z:float=-6.47 if low else 3.20
	var lane_x:float=[-23.72,-20.99,-20.02,-17.17][slot%4]
	var transfer_x:float=float(cpos[0])+(-.80 if slot%2==0 else .80)
	var floorpath:=PackedVector3Array()
	# Entrance starts just inside the public gate. Each node sits on a native
	# walkable floor; the transfer is beside the real chair, not through it.
	for xz:Vector2 in [Vector2(-1.9,-.36),Vector2(-6.2,-.21),Vector2(-10.0,0.),Vector2(-12.15,0.),Vector2(-14.42,0.),Vector2(-14.42,entry_z),Vector2(-17.06,entry_z),Vector2(-17.06,cross_z),Vector2(lane_x,cross_z),Vector2(lane_x,float(cpos[2])),Vector2(transfer_x,float(cpos[2]))]:
		var v:Vector3=d.foot(c.school.to_global(Vector3(xz.x,0.,xz.y)))
		if not v.is_finite():return PackedVector3Array()
		if floorpath.is_empty() or v.distance_squared_to(floorpath[-1])>.015:floorpath.append(v)
	_routes[key]=floorpath
	return floorpath
func _seat_base(c:Node3D,p:Dictionary,a:CharacterBody3D)->Vector3:
	var sk:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
	var hips:=sk.get_bone_global_pose(sk.find_bone("Bip01 Pelvis")).origin.y
	return c.room.point(p.seat)+Vector3.UP*((.075-hips)*a.body_art.scale.y)

func _launch(d:Node3D,c:Node3D,p:Dictionary,out:bool)->bool:
	if d.walkers.has(p.id) or d.walkers.size()>=d.WALKERS or not d.pool.get_scene(p.art,false):return false
	if out:
		# A and B feed opposite ends of the single T-shaped hall. Two pupils
		# approaching its central turn head-on would pin each other 0.25 m
		# from the same vertex. The next chair is released only after that
		# short indoor right-of-way clears; outside groups still walk together.
		for id:String in trips:
			if trips[id]=="out" and d.walkers.has(id) and c.school.to_local(d.walkers[id].global_position).x< -12.20:return false
	var path:=route(d,c,p).duplicate()
	if path.is_empty():return false
	if out:path.reverse()
	if not d.free_at(path[0]):return false
	# Refuse a close following pedestrian at the same transfer point.
	for id:String in trips:
		if d.walkers.has(id) and d.walkers[id].global_position.distance_squared_to(path[0])<2.:return false
	var actor:=Actor.new();actor.setup(p,"y_school","village_dismissal" if out else "village_gate",path,d.pool)
	# Enter the physics space at the real transfer. Adding at (0,0,0) first
	# creates a one-tick contact that can push a passing bystander sideways.
	actor.position=d.to_local(path[0]+Vector3.UP*.025);d.add_child(actor)
	if not actor.update_art(false):actor.queue_free();return false
	d.walkers[p.id]=actor;d.bodies_mounted+=1;actor.follow_once(path)
	if out:
		actor.release_chair(_seat_base(c,p,actor),c.school.global_rotation.y+float(c.positions[p.seat][3]))
		seated.erase(p.id)
	trips[p.id]="out" if out else "in"
	last_launch=pulse
	return true
func tick(d:Node3D,c:Node3D,stamp:int,nearby:bool,dt:float)->void:
	if not c.bound:return
	if not nearby:
		# An observer who follows a child outside the campus can still see
		# that same body on the public approach. Never stream new students
		# from the distant school just to fill the street.
		var following:=false
		for id:String in routed_after_gate:
			if d.walkers.has(id) and d.walkers[id].global_position.distance_squared_to(d.player.global_position)<d.OUT_M*d.OUT_M:
				following=true;break
		if not following:
			if populated:clear(d)
			return
	var m:=posmod(stamp,1440)
	if last_stamp!=-1 and (stamp<last_stamp or stamp-last_stamp>2 or floori(float(stamp)/1440.)!=floori(float(last_stamp)/1440.)):clear(d)
	if not populated:
		populated=true
		# Offscreen clock jumps/cold entry use the elapsed timetable. A group
		# that's already being watched never snaps into place at the bell.
		for id:String in c.presentation:
			var rank:=_rank(c.presentation[id])
			if m>=FIRST+rank*3+25 and m<BELL+rank*3+18:
				seated[id]=true;arrived[id]=true
			elif m>=BELL+rank*3+18:left[id]=true
	last_stamp=stamp;pulse+=dt
	for id:String in trips.keys():
		if not d.walkers.has(id):
			if routed_after_gate.has(id):left[id]=true;routed_after_gate.erase(id)
			extension.forget(id);trips.erase(id);continue
		var a:CharacterBody3D=d.walkers[id]
		if trips[id]=="public_shoulder":
			if extension.update(d,a,id,dt,pulse):
				d._remove(id);left[id]=true;trips.erase(id);routed_after_gate.erase(id)
			continue
		if not a.guided_arrived:continue
		var p:Dictionary=c.presentation[id]
		match trips[id]:
			"in":
				a.return_to_chair(_seat_base(c,p,a),c.school.global_rotation.y+float(c.positions[p.seat][3]))
				trips[id]="sit"
			"sit":
				if a.transit_seconds<=0.:
					d._remove(id);trips.erase(id);seated[id]=true;arrived[id]=true;handoffs_in+=1
			"out":
				var road:PackedVector3Array=verge.path(d,c,0,verge.NEAR_CURB)
				if road.is_empty():continue
				a.follow_once(road);trips[id]="to_curb";routed_after_gate[id]=true
				handoffs_out+=1
			"to_curb":
				if a.speaking>0. or not verge.clear_to_cross(d,c,pulse):continue
				var road:PackedVector3Array=verge.path(d,c,verge.NEAR_CURB,verge.FAR_CURB)
				if road.is_empty():continue
				a.follow_once(road);a.crossing_lock=true;trips[id]="crossing"
			"crossing":
				var road:PackedVector3Array=verge.path(d,c,verge.FAR_CURB,verge.LAST)
				if road.is_empty():continue
				a.follow_once(road);a.crossing_lock=false;trips[id]="leaving";crossed+=1
			"leaving":
				if extension.begin(d,a,id,pulse):
					trips[id]="public_shoulder";continue
				# At the end of a real route withdraw only when beyond stream
				# distance or hidden by actual local geometry.
				var cam:Camera3D=d.get_viewport().get_camera_3d()
				var hidden:=not cam or not cam.is_position_in_frustum(a.global_position+Vector3.UP)
				if not hidden:
					var ray:=PhysicsRayQueryParameters3D.create(cam.global_position,a.global_position+Vector3.UP,1)
					hidden=not d.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
				if hidden or d.player.global_position.distance_squared_to(a.global_position)>d.OUT_M*d.OUT_M:
					d._remove(id);left[id]=true;trips.erase(id);routed_after_gate.erase(id)
	if not nearby or m<FIRST or (m>LAST and seated.is_empty()) or trips.size()-routed_after_gate.size()>=LIMIT or pulse-last_launch<2.:return
	if _ordered.is_empty():
		_ordered=c.presentation.keys()
		_ordered.sort_custom(func(a:String,b:String)->bool:return _rank(c.presentation[a])<_rank(c.presentation[b]))
	for id:String in _ordered:
		if trips.has(id) or left.has(id):continue
		var p:Dictionary=c.presentation[id];var rank:=_rank(p)
		var out:=m>=BELL
		if out:
			if not seated.has(id) or m<BELL+rank*3:continue
		else:
			if arrived.has(id) or seated.has(id) or m<FIRST+rank*3:continue
		if _launch(d,c,p,out):break
