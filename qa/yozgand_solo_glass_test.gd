extends "res://qa/yozgand_sidearm_touch_test.gd"
## Native Solo gameplay: title + HUD, two independent panes, grounded stock car.
## Position fixtures use the real yard floor; no proxy contact or scripted break.
var actor:CharacterBody3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func place(parent:Node3D,pt:Vector3)->void:
	actor.reset_motion();actor.global_position=parent.to_global(pt);actor.last_safe_position=actor.global_position
	s.world.set_visit_focus(actor.global_position);await ticks(27)
func look(target:Vector3,eye:Vector3)->void:
	var d:=target-eye
	actor.yaw=atan2(-d.x,-d.z);actor.pitch=atan2(d.y,Vector2(d.x,d.z).length())
	await ticks(25)
func through(h:Node3D,x:float)->Dictionary:
	var a:Vector3=h.to_global(Vector3(x,1.84,5.72));var b:Vector3=h.to_global(Vector3(x,1.84,5.16))
	return actor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1,[actor.get_rid()]))
func run()->void:
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"actual title starts Solo"):await finish();return
	actor=s.visitor;prop=s.sidearm
	if "--yard-only" in OS.get_cmdline_user_args():
		await drive_yard();await finish();return
	var b:AnimatableBody3D=s.solo_openings.leaves[2].body
	var h:=b.get_parent_node_3d()
	if not actor.first_person:touch(&"camera")
	await place(h,Vector3(2.78,.31,6.11))
	await look(h.to_global(Vector3(2.78,1.67,5.4)),actor.global_position+Vector3.UP*1.21)
	check(b.state==0 and b.is_pane_shape(through(h,2.78).get("shape",-1)),"intact original pane blocks a real ray")
	touch(&"solo_punch");await ticks(7);touch(&"solo_punch");await ticks(28)
	check(b.state==1 and b.pane_visual.visible and is_instance_valid(b.cracks) and b.cracks.visible and not b.pane_shape.disabled,"two taps in one landed gesture: visible crack, still solid")
	touch(&"solo_punch");await ticks(36)
	check(b.state==2 and b.source==&"punch" and not b.pane_visual.visible and b.pane_shape.disabled and through(h,2.78).is_empty(),"second discrete landed punch clears only the original glass")
	check(through(h,2.395).get("collider")==b and through(h,3.6).get("collider")==h.get_node("Static"),"frame and neighboring fixed light remain physically present")
	await place(h,Vector3(155.,.30,155.));check(not b.can_process(),"house streams dormant")
	await place(h,Vector3(2.78,.31,6.76));check(b.can_process() and b.state==2 and through(h,2.78).is_empty(),"broken state survives streaming")
	check(s.solo_openings.candidate==2,"empty sash still has context on its frame")
	await drive_yard()
	await leave()
	if not check(await title_button("SoloButton") and await mount(),"new Solo from actual title"):await finish();return
	actor=s.visitor;prop=s.sidearm;b=s.solo_openings.leaves[2].body;h=b.get_parent_node_3d()
	if not actor.first_person:touch(&"camera")
	await place(h,Vector3(2.78,.31,7.08))
	check(b.state==0 and not b.pane_shape.disabled,"new Solo restores original intact mesh and solid")
	touch(ICON);await ticks(45)
	await look(h.to_global(Vector3(3.60,1.84,5.4)),actor.pivot.global_position)
	touch(FIRE);await ticks(32)
	check(b.state==0 and prop.charges==5,"first hit on fixed neighbor cannot break authored pane")
	await look(h.to_global(Vector3(2.78,1.84,5.4)),actor.pivot.global_position)
	touch(FIRE);await ticks(32)
	check(b.state==2 and b.source==&"arcade" and through(h,2.78).is_empty() and prop.charges==4,"actual Solo scenery action clears directly hit pane")
	print("SOLO_GLASS ",checks-failures,"/",checks)
	await finish()

func drive_yard()->void:
	var yard:=s.world.get_node("CivicDestinations/waste") as Node3D
	var b:=yard.get_node_or_null("CasementReturnStand/ReturnedPane") as AnimatableBody3D
	if not check(is_instance_valid(b),"second authored window on sorting stand in original salvage yard"):return
	var car:RigidBody3D=s.fleet.cars[0]
	var door:Vector3=s.fleet.door_position(car,0);door.y=s.world.visit_floor_at(door.x,door.z)+.06
	await place(s.world,s.world.to_local(door))
	await ticks(8);c._activate(&"context");await ticks(8)
	if not check(s.fleet.aboard and s.fleet.is_driver(),"player boards stock Opel driver seat"):return
	var spot:Vector3=yard.to_global(Vector3(2.50,0.,-1.75))
	var floor_hit:=PhysicsRayQueryParameters3D.create(spot+Vector3.UP*1.8,spot-Vector3.UP*1.8,1,[car.get_rid(),actor.get_rid()])
	var floor:=yard.get_world_3d().direct_space_state.intersect_ray(floor_hit)
	if not check(not floor.is_empty() and floor.normal.y>.94,"actual supporting yard floor at approach"):return
	# Keep stock car close to its settled ride datum, on the padded approach.
	var pose:=Transform3D(yard.global_basis*Basis(Vector3.UP,PI),Vector3(spot.x,float(floor.position.y)+car.get_spawn_origin_height_m(),spot.z))
	# Separate standstill negative control: place the exact lower bumper face
	# tangent to the FRONT of the real glass; do not issue a throttle command.
	var lower:=car.get_node("LowerCollision") as CollisionShape3D
	var nose:=-(lower.position.z-(lower.shape as BoxShape3D).size.z*.5)
	var glass_at:=yard.to_local(b.pane_shape.global_position)
	var contact_spot:=yard.to_global(Vector3(glass_at.x,yard.to_local(pose.origin).y,glass_at.z-.006-nose+.002))
	var rest_pose:=Transform3D(pose.basis,contact_spot)
	car.global_transform=rest_pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,rest_pose)
	car.resume_after_recovery(rest_pose.origin)
	var touched_at_rest:=false
	for _i in 10:
		await physics_frame
		if b in car.get_colliding_bodies():touched_at_rest=true
	check(touched_at_rest and b.state==0,"real stationary bumper contact leaves pane intact")
	car.global_transform=pose;car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	PhysicsServer3D.body_set_state(car.get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,pose)
	car.resume_after_recovery(pose.origin) # official relocation boundary clears drivetrain distance accumulator
	await ticks(65)
	var start:=car.global_position
	check(b.state==0 and start.distance_to(pose.origin)<.8,"stationary car settles without breaking the pane")
	c.keyboard_keys[KEY_W]=true
	var reached:=false;var speed:=0.;var supported_frames:=0
	for k in 275:
		await physics_frame
		speed=maxf(speed,Vector2(car.linear_velocity.x,car.linear_velocity.z).length())
		if car.observed().contact_count>=3:supported_frames+=1
		if b in car.get_colliding_bodies():reached=true
		if b.state==2:break
	c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true
	await ticks(12);c.keyboard_keys.erase(KEY_SPACE)
	print("GLASS_YARD_DRIVE approach=",yard.to_local(start)," end=",yard.to_local(car.global_position)," speed_m_s=",speed," grounded_frames=",supported_frames," native_pane_contact=",reached," state=",b.state," bodies=",car.get_colliding_bodies().map(func(v):return v.name))
	check(speed>1.10 and supported_frames>=12 and reached and car.global_position.distance_to(start)>1.6 and b.state==2 and b.source==&"car" and b.pane_shape.disabled,"grounded driving input reaches actual low glazed article; original steel/wood scene unchanged")
	check(is_instance_valid(yard.get_node("CasementReturnStand/Timber")),"timber stand survives the collision")
