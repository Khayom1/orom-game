extends "res://qa/yozgand_world_physics_stress.gd"
## Stock Solo terrain, actual street/verge data and actual resident art/capsule.
## The observer is placed between tests. Only the temporary roadworks barrier
## and the test walker are fixtures; its world position is never assigned again.
const Resident:=preload("res://game/people/district_actor.gd")
const Roster:=preload("res://game/people/district_schedule.gd")
var d:Node3D
var jobs:=0
func _floor_at(q:Vector3)->Vector3:
	return d.foot(q,false)
func candidate(h:Dictionary)->PackedVector3Array:
	var gate:Vector3=d.home_life._v(h.verge)
	var along:=PackedVector3Array([gate])
	for raw:Array in h.street:along.append(d.home_life._v(raw))
	along.append(d.home_life._v(d.home_life.homes[h.neighbor].verge))
	for i in range(1,along.size()):
		var unit:=along[i]-along[i-1];var length:=unit.length()
		if length<11.:continue
		unit/=length
		var a:=along[i-1]+unit*1.3
		var b:=a+unit*8.
		var observer:=a+Vector3(-unit.z,0,unit.x)*8.
		observer.y=world.visit_floor_at(observer.x,observer.z)+.07
		place(observer);await ticks(36)
		var ok:=true
		for s in range(0,17):
			var foot:=_floor_at(a+unit*float(s)*.5)
			if not foot.is_finite() or not d.home_life._outside_lane(foot) or not d.free_at(foot):ok=false;break
		if not ok:continue
		return PackedVector3Array([_floor_at(a),_floor_at(a+unit*3.8),_floor_at(b)])
	return PackedVector3Array()
func barrier(where:Vector3,axis:Vector3,wide:bool)->StaticBody3D:
	var wall:=StaticBody3D.new();wall.collision_layer=16 if wide else 1;wall.collision_mask=0
	var box:=BoxShape3D.new();box.size=Vector3(6.2 if wide else .52,1.5,.58)
	var col:=CollisionShape3D.new();col.shape=box;wall.add_child(col)
	wall.rotation.y=atan2(axis.x,axis.z);wall.position=where+Vector3.UP*.75
	d.add_child(wall);wall.global_position=where+Vector3.UP*.75;return wall
func trial(zone:String,wide:bool)->bool:
	var route:=PackedVector3Array()
	var home:Dictionary={}
	var count:=0
	for row:Dictionary in d.home_life.all_sites():
		if row.zone!=zone or row.street.is_empty():continue
		count+=1;if count>14:break
		route=await candidate(row)
		if not route.is_empty():home=row;break
	if route.is_empty():return check(false,zone+" no grounded native verge")
	var wall:=barrier(route[1],(route[2]-route[0]).normalized(),wide)
	var person:Dictionary=d.home_life.person(home)
	var a:=Resident.new();a.setup(person,"qa_street","walk_to_rank",route,d.pool)
	a.set_meta(&"street_trip",true);a.position=d.to_local(route[0]+Vector3.UP*.025);d.add_child(a)
	if not check(a.update_art(false),zone+" real resident rig"):
		a.queue_free();wall.queue_free();return false
	a.follow_once(PackedVector3Array([route[2]]))
	var prev:=a.global_position;var max_step:=0.;var off_lane:=0;var grounded:=0;var in_motion:=0;var saw_block:=false;var released:=false
	for frame in 2000:
		await physics_frame
		var now:=a.global_position
		max_step=maxf(max_step,Vector2(now.x-prev.x,now.z-prev.z).length())
		if not d.home_life._outside_lane(now):off_lane+=1
		if frame>12:
			grounded+=int(a.is_on_floor());in_motion+=1
		prev=now
		if a.blocked_ticks>0:saw_block=true
		if wide and frame==660:
			check(saw_block and not a.guided_arrived and (now-route[0]).dot((route[2]-route[0]).normalized())<3.8,zone+" closed sidewalk holds; does not turn away or cross the road")
			wall.queue_free();released=true
		if a.guided_arrived:break
	check(saw_block and a.guided_arrived,zone+" retains and reaches the same destination")
	check(released or a.clearance.accepted>0,zone+" uses verified grounded same-side bypass")
	check(off_lane==0 and max_step<.09 and grounded>=in_motion-2,zone+" supported continuous movement never enters carriageway")
	print("STREET_TRIAL ",zone," home=",home.id," target=",route[2]," physical_walk_m=",a.distance_walked," stall=",a.blocked_ticks," accepted=",a.clearance.accepted," no_road=",off_lane," max_tick=",max_step," grounded=",grounded,"/",in_motion)
	a.follow_once(PackedVector3Array([a.global_position+Vector3.UP*2.0]))
	await ticks(30);check(not a.guided_arrived,zone+" same x/z on a different floor is not arrival")
	a.queue_free();if is_instance_valid(wall):wall.queue_free()
	await ticks(5);jobs+=1;return true
func run()->void:
	if not check(await mount_solo(),"normal title -> Solo"):quit(1);return
	d=world.find_child("DistrictResidents",true,false)
	if not check(is_instance_valid(d),"actual district and performance-budgeted workers"):quit(1);return
	await trial("yozgand",false)
	await trial("dehbaland",false)
	await trial("panj",true)
	check(jobs==3,"three actual map regions tested")
	print("STREET_MOVEMENT ",checks-failures,"/",checks)
	game.return_to_menu();await ticks(5);quit(1 if failures else 0)
