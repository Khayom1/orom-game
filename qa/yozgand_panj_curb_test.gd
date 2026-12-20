extends "res://qa/yozgand_world_physics_stress.gd"
## Representative measured street edge only. After the declared local starting
## placements, the original controls, character and chassis own every movement.
const Rural = preload("res://game/rural_layout.gd")
const Finish = preload("res://game/chashmasor_streetscape.gd")
var town:Node3D
var finish:=Finish.new()
var before:bool

func sample(j:int,k:int)->Dictionary:
	var street:Dictionary=Rural.CHASHMASOR_STREETS[1]
	var points:Array=street.points
	var a:Vector2=finish._v2(points[j-1]);var b:Vector2=finish._v2(points[j])
	var n:=maxi(1,roundi(a.distance_to(b)/1.25))
	var ca:float=(k+.013)/n;var cb:float=(k+.987)/n
	var left:Vector2=finish._crest(points,j-1,-1.)
	var right:Vector2=finish._crest(points,j,-1.)
	var normal:=left.lerp(right,(ca+cb)*.5)
	var start:Vector2=a.lerp(b,ca)+left.lerp(right,ca)*(street.width+.017)
	var end:Vector2=a.lerp(b,cb)+left.lerp(right,cb)*(street.width+.017)
	var distance:=INF
	for z:float in finish.CUTS[1]:
		distance=minf(distance,minf(absf(start.y-z),absf(end.y-z)))
	var mid:=(start+end)*.5
	var rise:=lerpf(.017,.081,smoothstep(1.21,2.28,distance))
	return {"point":town.to_global(finish._ground(mid+normal*.105,rise-.001)),
		"across":(town.global_basis*Vector3(normal.x,0.,normal.y)).normalized()}

func support(point:Vector3,except:Array[RID]=[])->Dictionary:
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*1.3,point-Vector3.UP*1.0,1,except))

func run()->void:
	before=OS.get_cmdline_user_args().has("--curb-before")
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	if not check(await mount_solo(),"stock Title→Solo district"):quit(1);return
	var panj:Node3D=world.panj
	world.set_visit_focus(panj.approach_origin)
	for i in 300:
		if panj.built:break
		await ticks(1)
	town=panj.get_node_or_null("PanjPublicRealm")
	if not check(is_instance_valid(town) and panj.built,"authored Panj builds in normal Solo visit"):quit(1);return
	var rim:=town.get_node_or_null("FootwayFurniture/PanjRaisedCurb") as CollisionShape3D
	check(rim==null if before else is_instance_valid(rim) and rim.shape.get_faces().size()<=288 and rim.shape.get_faces().size()>=18,
		"baseline lacks curb or candidate contains one bounded shape in existing public footway body")
	var raised:=sample(8,2)
	for site in [Vector2i(8,2),Vector2i(8,3),Vector2i(9,0)]:
		var p:Vector3=sample(site.x,site.y).point
		var hit:=support(p,[actor.get_rid()])
		if not check(not hit.is_empty(),"native roadside support exists"):
			quit(1);return
		var delta:float=p.y-hit.position.y
		print("PANJ_CURB_RAY slab=",site," apparent_minus_contact_m=",delta," collider=",hit.collider.name)
		check(delta>.055 and hit.collider.name==&"PadSupport" if before else absf(delta)<.007 and hit.collider.name==&"FootwayFurniture",
			"native support matches reviewed original raised curb" if not before else "captured native flat/raised art mismatch")
	var out_of_reach:=sample(9,2)
	var out_hit:=support(out_of_reach.point,[actor.get_rid()])
	check(not out_hit.is_empty() and out_hit.collider.name==&"PadSupport","unreviewed raised sidewalk outside the bounded stretch stays untouched")
	var curb_cut:=sample(8,1)
	var cut_hit:=support(curb_cut.point,[actor.get_rid()])
	check(not cut_hit.is_empty() and cut_hit.collider.name==&"PadSupport" and absf(curb_cut.point.y-cut_hit.position.y)<.028,
		"existing flush pedestrian crossing remains flat physical pavement")
	await walk_cut(curb_cut)
	await drive_raised_bend(raised)
	game.return_to_menu()
	await ticks(7)
	print("PANJ_CURB_NATIVE ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)

func walk_cut(cut:Dictionary)->void:
	var across:Vector3=cut.across
	var start:Vector3=cut.point-across*1.05
	var hit:=support(start,[actor.get_rid()])
	if not check(not hit.is_empty(),"existing crossing approach has real floor"):return
	start.y=hit.position.y+.1
	place(start)
	actor.yaw=atan2(across.x,across.z)
	await ticks(32)
	var dry_start:=actor.global_position
	var e:=InputEventKey.new()
	e.keycode=KEY_S;e.physical_keycode=KEY_S;e.pressed=true
	Input.parse_input_event(e);Input.flush_buffered_events()
	var contacts:=0
	for i in 104:
		await ticks(1)
		contacts+=int(actor.is_on_floor())
	e=InputEventKey.new();e.keycode=KEY_S;e.physical_keycode=KEY_S;e.pressed=false
	Input.parse_input_event(e);Input.flush_buffered_events();await ticks(32)
	var travel:=across.dot(actor.global_position-dry_start)
	print("PANJ_CURB_WALK cut_travel_m=",travel," grounded=",contacts)
	check(travel>1.3 and contacts>=100,"native actor walks smoothly across the unchanged cut")

func drive_raised_bend(raised:Dictionary)->void:
	var fleet:Node=game.session.fleet
	var controls:Control=game.session.visit_controls
	var car:RigidBody3D=fleet.cars[0]
	var door:Vector3=fleet.door_position(car,0)
	door.y=world.visit_floor_at(door.x,door.z)+.07
	place(door)
	await ticks(18)
	controls._activate(&"context");await ticks(15)
	if not check(fleet.is_driver() and fleet.current==car,"existing native driver-seat HUD enters stock Opel"):return
	var across:Vector3=raised.across
	var along:=across.cross(Vector3.UP)
	# Raise the driver's left wheel on the chosen original slab without using
	# a hidden test obstacle. Car's centerline is offset from that wheel.
	var half_track:float=float(car.get_vehicle_spec().track.x)*.5
	var start:Vector3=raised.point-across*2.10+along*half_track
	world.set_visit_focus(start)
	await ticks(16)
	var hit:=support(start,[actor.get_rid(),car.get_rid()])
	if not check(not hit.is_empty() and hit.collider.name==&"PadSupport","vehicle begins on verified ordinary pavement"):return
	var flat_y:float=hit.position.y
	start.y=flat_y+car.get_spawn_origin_height_m()+.065
	var pose:=Transform3D(Basis.looking_at(across),start)
	car.freeze=true
	car.global_transform=pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(start)
	controls.keyboard_keys[KEY_SPACE]=true
	await ticks(13)
	car.freeze=false;car.sleeping=false
	await ticks(34)
	var actual_start:=car.global_position
	controls.keyboard_keys.erase(KEY_SPACE);controls.keyboard_keys[KEY_W]=true
	var most_lift:=0.;var high:=0;var grounded:=0;var max_step:=0.;var prev:=actual_start;var encountered:Dictionary={};var steady:=0.
	for i in 145:
		await ticks(1)
		var wheels:Array=car.ground_trace_wheels()
		for w:Dictionary in wheels:
			var p:Vector3=w.get("support_at",Vector3.INF)
			if p.is_finite() and p.distance_to(raised.point)<2.2 and w.grounded:
				var elevation:=p.y-flat_y
				most_lift=maxf(most_lift,elevation)
				if elevation>.04 and (instance_from_id(w.support_object_id) as Node).name==&"FootwayFurniture":
					high+=1
		for body in car.get_colliding_bodies():
			if is_instance_valid(body):encountered[body.get_path()]=true
		grounded+=int(car.observed().contact_count>=3)
		steady=maxf(steady,car.linear_velocity.length())
		max_step=maxf(max_step,car.global_position.distance_to(prev));prev=car.global_position
	controls.keyboard_keys.erase(KEY_W)
	controls.keyboard_keys[KEY_SPACE]=true
	await ticks(95)
	controls.keyboard_keys.erase(KEY_SPACE)
	var travel:=across.dot(car.global_position-actual_start)
	var pace:=car.linear_velocity.slide(Vector3.UP).length()
	print("PANJ_CURB_DRIVER elevated_wheel_hits=",high," rise_m=",most_lift," travel_m=",travel," supported_frames=",grounded," max_frame_m=",max_step," braked_mps=",pace," peak_mps=",steady," blockers=",encountered.keys()," hold=",car.observed().hold)
	check(travel>2.4 and grounded>=136 and max_step<.25 and pace<.24,"ordinary native car crosses and brakes without sticking or hopping")
	check(high==0 and most_lift<.03 if before else high>=2 and most_lift>.045 and most_lift<.11,
		"native wheel support reacts to added raised curb rather than the flat pad")
