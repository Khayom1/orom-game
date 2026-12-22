extends RefCounted
## Watched school changes are physical hand-offs. A real chair owns the pupil
## until an aisle is clear. Single-file traffic protects the narrow open doorway.
## Nothing is moved by interpolation through a door, wall, desk, or the observer.
const Actor:=preload("res://game/people/district_actor.gd")
const Chairs:=preload("res://game/people/chairs.json")
var queued:Dictionary={}
var trip:Dictionary={}
var completed_out:=0
var completed_in:=0
var released_to_yard:=0
var known_room:=false
var last_minute:=-1
func clear()->void:queued.clear();trip.clear();known_room=false;last_minute=-1
func _lane(p:Dictionary)->float:
	# Left aisle of the pair's furniture, then the 0.78m transverse aisle.
	return [-5.25,-2.95,.21,2.56][clampi(floori(float(p.seat)/6.),0,3)]
func build_route(d:Node3D,p:Dictionary,outward:bool)->PackedVector3Array:
	var sc:Node3D=d.classroom.school;var raw:Array=Chairs.data[int(p.seat)]
	var x:=_lane(p);var z:=float(raw[2]);var cross:=1.075 if z>.75 else -1.08
	var points:Array[Vector3]=[Vector3(x,0,z),Vector3(x,0,cross),Vector3(0,0,cross),Vector3(0,0,3.55),Vector3(0,0,5.58),Vector3(0,0,6.8)]
	var side:=1. if int(p.seat)%2==0 else -1.
	var yard:=Vector3(side*(2.55+float(int(p.seat)%3)*.95),0,7.1+float(int(p.seat)%4)*.68)
	points.append(Vector3(0,0,yard.z));points.append(yard)
	var out:=PackedVector3Array()
	for local:Vector3 in points:
		var v:Vector3=d.foot(sc.to_global(local));if not v.is_finite():return PackedVector3Array()
		if out.is_empty() or out[-1].distance_squared_to(v)>.012:out.append(v)
	if not outward:out.reverse()
	return out
func _chair_yaw(d:Node3D,p:Dictionary)->float:
	return d.classroom.school.global_rotation.y+float(Chairs.data[int(p.seat)][3])
func _seat_base(d:Node3D,p:Dictionary,a:CharacterBody3D)->Vector3:
	var s:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
	var hip:=s.get_bone_global_pose(s.find_bone("Bip01 Pelvis")).origin.y
	return d.classroom.point(p.seat)+Vector3.UP*((.075-hip)*a.body_art.scale.y)
func _mount_from_seat(d:Node3D,p:Dictionary)->bool:
	if d.walkers.has(p.id) or not d.pool.get_scene(p.art,false):return false
	if d.walkers.size()>=d.WALKERS:
		var worst:=13.*13.;var key:=""
		for id:String in d.walkers:
			var other:CharacterBody3D=d.walkers[id];var dist:=other.global_position.distance_squared_to(d.player.global_position)
			if not trip.has(id) and dist>worst and not d._watched(other.global_position):worst=dist;key=id
		if key.is_empty():return false
		d._remove(key)
	var path:=build_route(d,p,true)
	if path.size()<5 or not d.free_at(path[0]):return false
	var a:=Actor.new();a.setup(p,"panj_school","going_to_yard",path,d.pool)
	a.position=d.to_local(path[0]+Vector3.UP*.025);d.add_child(a)
	if not a.update_art(false):a.queue_free();return false
	d.walkers[p.id]=a;d.bodies_mounted+=1
	a.follow_once(path);a.release_chair(_seat_base(d,p,a),_chair_yaw(d,p))
	trip[p.id]="out";queued.erase(p.id);return true
func _route_back(d:Node3D,p:Dictionary,a:CharacterBody3D)->bool:
	var path:=build_route(d,p,false);if path.size()<5:return false
	a.activity="going_to_class";a.set_meta(&"activity",a.activity);a.follow_once(path)
	trip[p.id]="in";return true
func pre(d:Node3D,inside:Array)->void:
	if not is_instance_valid(d.classroom) or d.player.global_position.distance_squared_to(d.classroom.global_position)>42.*42.:
		clear();return
	var sc:Node3D=d.classroom
	if last_minute>=0 and (d.stamp<last_minute or d.stamp-last_minute>2):
		# Explicit saves / QA clock jumps cross whole shifts, not walking time.
		# Discard transient seat ownership; the new cohort has the same desks.
		for old_id:String in d.walkers.keys():
			if d.walkers[old_id].site=="panj_school" and d.rows[old_id].category=="student":d._remove(old_id)
		sc.release();queued.clear();trip.clear()
	last_minute=d.stamp
	if not known_room:known_room=true
	for id:String in sc.seated:
		if d.duties[id].activity not in ["class","class_break"] and not d.walkers.has(id):queued[id]=true
	for id:String in trip.keys():
		if not d.walkers.has(id):trip.erase(id);continue
		var a:CharacterBody3D=d.walkers[id]
		if not a.guided_arrived:continue
		var p:Dictionary=d.rows[id]
		if trip[id]=="out":
			completed_out+=1
			var duty:Dictionary=d.duties[id]
			if duty.site=="panj_school" and duty.activity not in ["class","class_break"]:
				a.reassign(duty.activity,d._route(p,duty))
			else:
				# A period ended before the pedestrian cleared the doorway.
				# Finish reaching the yard before re-entering; never reverse a
				# visible pupil or move them straight to their desk.
				a.reassign("arrival",d._route(p,{"site":"panj_school","lane":p.seat,"activity":"arrival"}))
			released_to_yard+=1;trip.erase(id)
		elif trip[id]=="in":
			a.return_to_chair(_seat_base(d,p,a),_chair_yaw(d,p));trip[id]="sit"
		elif trip[id]=="sit" and a.transit_seconds<=0.:
			d._remove(id);completed_in+=1;trip.erase(id)
	# Only one pupil in the narrow door route at a time. All still waiting
	# pupils remain rendered in their existing seats in this observer session.
	if trip.is_empty():
		var ordered:=queued.keys()
		ordered.sort_custom(func(a:String,b:String)->bool:return int(d.rows[a].seat)>int(d.rows[b].seat))
		for id:String in ordered:
			var p:Dictionary=d.rows[id]
			if d.duties[id].activity in ["class","class_break"]:queued.erase(id);continue
			if _mount_from_seat(d,p):break
	if trip.is_empty():
		for id:String in d.walkers:
			var p:Dictionary=d.rows[id];var a:CharacterBody3D=d.walkers[id]
			if p.category=="student" and a.site=="panj_school" and d.duties[id].activity in ["class","class_break"]:
				if _route_back(d,p,a):break
	for id:String in queued:
		if not d.walkers.has(id) and not inside.has(d.rows[id]):inside.append(d.rows[id])
