extends SceneTree
## Start via the real Title and use the original parking geometry untouched.
## A single documented setup before boarding puts the third stock vehicle
## 6m behind the gap. No body, floor, scene or velocity is injected
## after ordinary seat entry except the nonphysical touch/keyboard controls.
## --panj selects the same native drive beside the Panj grocery frontage.
## --assert-v7-trap permits a before-proof against the previous runtime.
const MASK=31
var game:Node
var world:Node3D
var actor:CharacterBody3D
var fleet:Node3D
var car:RigidBody3D
var panj:Node3D
var scene_space:PhysicsDirectSpaceState3D
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func tap(p:Vector2)->void:
	for down in [true,false]:
		var e:=InputEventScreenTouch.new();e.index=18;e.pressed=down;e.position=root.get_final_transform()*p
		Input.parse_input_event(e); Input.flush_buffered_events()
		await ticks(2)
func ground(p:Vector3)->Dictionary:
	var exclude: Array[RID]=[actor.get_rid(),car.get_rid()]
	return fleet._ground(Vector2(p.x,p.z),exclude)
func pose(raw:Vector3,forward:Vector3)->Transform3D:
	var h:=ground(raw)
	if h.is_empty():return Transform3D(Basis.IDENTITY,Vector3.INF)
	return Transform3D(Basis.looking_at(forward.slide(h.normal).normalized(),h.normal),h.position+h.normal*car.get_spawn_origin_height_m())
func body_clear(p:Transform3D)->bool:
	if not p.origin.is_finite() or not world.valid_visit_position(p.origin):return false
	var shape:=BoxShape3D.new()
	var size:Vector3=car.get_meta("hull_dims")
	# Match conservative gameplay parking swept dimensions, not vehicle visual bbox.
	shape.size=Vector3(size.x+.10,size.y-.24,size.z+.14)
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=shape;q.collision_mask=MASK
	q.exclude=[actor.get_rid(),car.get_rid()]
	q.transform=Transform3D(p.basis,p.origin+p.basis.y*(size.y*.5+.16-car.get_spawn_origin_height_m()))
	return scene_space.intersect_shape(q,1).is_empty()
func door(p:Transform3D,i:int)->Dictionary:
	var datum:Vector3=car.get_visual_datum_local_m()
	var dims:Vector3=car.get_meta("hull_dims")
	var h:Vector3=fleet._handle_local(i,car)
	var side:float=fleet._side(i)
	var handle:Vector3=p*(datum+h)
	var anchor:Vector3=p*(datum+Vector3(side*(dims.x*.5+.63),0.,h.z))
	var capsule:=CapsuleShape3D.new();capsule.radius=(actor.collision_shape.shape as CapsuleShape3D).radius;capsule.height=actor._standing_height
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=capsule;q.collision_mask=MASK
	q.exclude=[actor.get_rid(),car.get_rid()]
	for offset:Vector2 in [Vector2.ZERO,Vector2(.25,0.),Vector2(.15,-.27),Vector2(.15,.27)]:
		var candidate:=anchor+p.basis*Vector3(side*offset.x,0.,offset.y)
		var hit:=ground(candidate)
		if hit.is_empty() or not world.valid_visit_position(hit.position):continue
		q.transform.origin=hit.position+Vector3.UP*(.04+capsule.height*.5)
		if not scene_space.intersect_shape(q,1).is_empty():continue
		var path:=PhysicsRayQueryParameters3D.create(handle,q.transform.origin,MASK,[actor.get_rid(),car.get_rid()])
		if not scene_space.intersect_ray(path).is_empty():continue
		return {"at":hit.position,"door":i}
	return {}
func run()->void:
	root.size=Vector2i(1280,720)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(1);return
	await ticks(8);game=current_scene
	var b:=game.find_child("SoloButton",true,false) as Button
	if b==null:quit(1);return
	await tap(b.get_global_rect().get_center())
	for i in 2200:
		if is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.fleet.parking_ready:break
		await physics_frame
	world=game.session.world;actor=game.session.visitor;fleet=game.session.fleet;car=fleet.cars[0];panj=world.panj
	scene_space=actor.get_world_3d().direct_space_state
	var doors_clear:=0;var count:=0
	for c:RigidBody3D in fleet.cars:
		for seat in 4:
			count+=1
			doors_clear+=int(not fleet._safe_exit(c,seat).is_empty())
	print("EXIT_SCOUT_ORIGINAL_BAYS ",doors_clear,"/",count)
	car=fleet.cars[1]
	var a:RigidBody3D=fleet.cars[0]
	var b0:RigidBody3D=fleet.cars[2]
	var left_start:=a.global_transform
	var right_start:=b0.global_transform
	var forward:=Vector3.ZERO
	var chosen:=Vector3.INF
	var approach:=Vector3.INF
	var panj_case:="--panj" in OS.get_cmdline_user_args()
	if panj_case:
		var anchor:Vector3=panj.approach_origin
		actor.global_position=anchor+Vector3.UP*.08
		actor.last_safe_position=actor.global_position
		actor.reset_motion()
		world.set_visit_focus.call_deferred(anchor)
		for i in 290:
			await physics_frame
			if panj.built:break
		await ticks(20)
		if not panj.built:print("EXIT_PANJ_PARK exact civic did not load");quit(2);return
		forward=Vector3(-.566548,0.,-.824029).normalized()
		var side:=Vector3(-forward.z,0.,forward.x)
		var nominal:=Vector3(2874.824,13.60667,5609.082)
		chosen=Vector3.INF
		approach=Vector3.INF
		var best_count:=-1
		for offset_x in [0.,.03,-.03,.06,-.06,.09,-.09,.12,-.12,.15,-.15]:
			for i in range(-9,10):
				var raw:Vector3=nominal+side*float(offset_x)+forward*(float(i)*.025)
				var pp:=pose(raw,forward)
				if not body_clear(pp) or not door(pp,0).is_empty() or not door(pp,1).is_empty():continue
				if door(pp,2).is_empty() and door(pp,3).is_empty():continue
				var possible:=true;var n:=0
				for distance in [1.,2.,3.,4.,5.,6.]:
					if not body_clear(pose(raw-forward*distance,forward)):possible=false;break
				if not possible:continue
				for drift in [-.12,-.08,-.04,0.,.04,.08,.12]:
					var memo:=pose(raw+forward*float(drift),forward)
					if body_clear(memo) and door(memo,0).is_empty() and door(memo,1).is_empty() and not(door(memo,2).is_empty() and door(memo,3).is_empty()):n+=1
				if n>best_count:chosen=raw;approach=raw-forward*6.;best_count=n
		if not chosen.is_finite():
			print("EXIT_PANJ_PARK no physical rear-only candidate");quit(2);return
		print("EXIT_PANJ_PARK_CHOSEN ",JSON.stringify({"chosen":str(chosen),"initial_setup":str(approach),"forward":str(forward),"sample_drift_guard_passes":best_count}))
	else:
		var mid:Vector3=(a.global_position+b0.global_position)*.5
		forward=(-a.global_basis.z).slide(Vector3.UP).normalized()
		var side:=Vector3(-forward.z,0.,forward.x)
		chosen=Vector3.INF
		approach=Vector3.INF
		for lateral in [0.,.07,-.07,.14,-.14,.21,-.21,.28,-.28]:
			for i in range(0,120):
				var raw:Vector3=mid+side*float(lateral)-forward*(.4+float(i)*.025)
				var pp:=pose(raw,forward)
				if not body_clear(pp) or not door(pp,0).is_empty() or not door(pp,1).is_empty():continue
				var options:=[door(pp,2),door(pp,3)]
				if options[0].is_empty() and options[1].is_empty():continue
				var possible:=true
				for distance in [1.,2.,3.,4.,5.,6.]:
					if not body_clear(pose(raw-forward*distance,forward)):possible=false;break
				if not possible:continue
				print("EXIT_STOCK_GAP_CANDIDATE ",JSON.stringify({"target":str(raw),"forward":str(forward),"lateral":lateral,"aft_offset":.4+float(i)*.025,"rear_options":str(options),"stock_car0":str(a.global_position),"stock_car2":str(b0.global_position)}))
				chosen=raw;approach=raw-forward*6.
				break
			if chosen.is_finite():break
		if not chosen.is_finite():
			print("EXIT_STOCK_GAP no physical rear-only candidate");quit(2);return
	var p0:=pose(approach,forward)
	car.freeze=true;car.global_transform=p0;car.resume_after_recovery(p0.origin)
	await ticks(16)
	var door0:Vector3=fleet.door_position(car,0)
	var h0:=ground(door0)
	if h0.is_empty():quit(2);return
	actor.reset_motion();actor.global_position=h0.position+Vector3.UP*.06;actor.last_safe_position=actor.global_position
	await ticks(25)
	var c:Control=game.session.visit_controls
	if c.context_action!=&"district_vehicle_enter":print("EXIT_STOCK_GAP no exterior door");quit(2);return
	await tap(c.action_centers()[&"context"])
	if not fleet.is_driver() or fleet.current!=car:print("EXIT_STOCK_GAP did not board check");quit(2);return
	await tap(c.action_centers()[&"reverse"])
	await tap(c.action_centers()[&"range_d"])
	if car.driver_range!=1:print("EXIT_STOCK_GAP Drive selection failed");quit(2);return
	var initial:=car.global_position
	var last:=initial
	var peak_step:=0.;var supports:=0;var measure:=0
	for i in 870:
		var p1:=car.global_position
		var r:float=(chosen-p1).dot(forward)
		var v:float=car.linear_velocity.slide(Vector3.UP).length()
		supports+=int(car.observed().contact_count>=3);measure+=1
		peak_step=maxf(peak_step,p1.distance_to(last));last=p1
		var speed_goal:=1.45 if r>.45 else .62
		c.keyboard_keys[KEY_W]=v<speed_goal-.07
		c.keyboard_keys[KEY_SPACE]=v>speed_goal+.12
		if r<maxf(.085,v*v/14.+.05):break
		await physics_frame
	c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true
	await ticks(125);c.keyboard_keys.erase(KEY_SPACE)
	var car_stop:=car.global_position
	var stop_speed:float=car.linear_velocity.length()
	var chosen_exit:Dictionary=fleet._safe_exit(car,0)
	var both_front_blocked:=door(car.global_transform,0).is_empty() and door(car.global_transform,1).is_empty()
	var exposed_rear:Dictionary=fleet._safe_exit(car,2)
	var no_blocker_move:=left_start.is_equal_approx(a.global_transform) and right_start.is_equal_approx(b0.global_transform)
	print("EXIT_STOCK_GAP_DRIVE ",JSON.stringify({"distance_m":initial.distance_to(car_stop),"stock_clear_approach_frames":supports,"frames":measure,"max_step_m":peak_step,"end_speed_mps":stop_speed,"desired_end":str(chosen),"location":"Panj visitor street" if panj_case else "Yozgand original bays","actual_end":str(car_stop),"initial":str(initial),"both_front_blocked":both_front_blocked,"chosen_exit":str(chosen_exit),"rear_probe":str(exposed_rear),"stock_neighbors_unmoved":no_blocker_move}))
	await tap(c.action_centers()[&"exit_vehicle"])
	await ticks(40)
	print("EXIT_STOCK_GAP_OUTCOME ",JSON.stringify({"aboard":fleet.aboard,"seat":fleet.seat_index,"native_alert":fleet._alert.text,"actor_position":str(actor.global_position),"standing":actor.is_on_floor()}))
	var proof:=initial.distance_to(car_stop)>5. and supports>=measure*.97 and peak_step<.5 and stop_speed<.2 and not exposed_rear.is_empty() and no_blocker_move and both_front_blocked
	if "--assert-v7-trap" not in OS.get_cmdline_user_args():
		proof=proof and int(chosen_exit.get("door",-1)) in [2,3] and not fleet.aboard and actor.is_on_floor()
		if proof:
			var start_foot:=actor.global_position
			actor.yaw=atan2(forward.x,forward.z)
			c.move_vector=Vector2.UP*.78
			await ticks(58);c.move_vector=Vector2.ZERO
			var foot_m:=actor.global_position.distance_to(start_foot)
			print("EXIT_STOCK_GAP_WALK ",foot_m," grounded=",actor.is_on_floor())
			proof=foot_m>1.0 and actor.is_on_floor()
	else:
		proof=proof and chosen_exit.is_empty() and fleet.aboard
	print("EXIT_STOCK_GAP_GATE ",proof)
	quit(0 if proof else 1)
