extends "res://qa/yozgand_sidearm_touch_test.gd"
## Real stock Solo, real player capsule and physical touch input. Setup placement
## moves the actor between distant homes, not through the aperture being tested.
var openings:Node
var actor:CharacterBody3D
func ticks(n:int)->void:
	for i in n:await physics_frame
func place(house:Node3D,at:Vector3)->void:
	actor.reset_motion()
	actor.global_position=house.to_global(at)
	actor.last_safe_position=actor.global_position
	s.world.set_visit_focus(actor.global_position)
	await ticks(22)
func ray(h:Node3D,x:float,y:float,z:float)->Node:
	var q:=PhysicsRayQueryParameters3D.create(h.to_global(Vector3(x,y,z+.29)),h.to_global(Vector3(x,y,z-.45)),1)
	return actor.get_world_3d().direct_space_state.intersect_ray(q).get("collider") as Node
func walk(house:Node3D,dir:Vector3,n:int)->void:
	var direction:Vector3=house.global_basis*dir
	actor.yaw=atan2(-direction.x,-direction.z)
	s.visit_controls.move_vector=Vector2.UP*.75
	await ticks(n);s.visit_controls.move_vector=Vector2.ZERO
	await ticks(5)
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock Solo title touch mounts"):await finish();return
	openings=s.solo_openings;actor=s.visitor
	if not check(is_instance_valid(openings) and openings.leaves.size()>=5,"mounted original three entry doors, native casement and kitchen"):await finish();return
	for id in [0,1]:
		var row:Dictionary=openings.leaves[id]
		var b:=row.body as AnimatableBody3D
		var h:=b.get_parent_node_3d();var x:=0. if id==0 else -1.4;var z:=5.4 if id==0 else 5.1
		await place(h,Vector3(x,.3,z+1.25))
		check(ray(h,x,1.22,z)==b,"closed textured entry hits its actual leaf "+str(id))
		check(openings.candidate==id and s.visit_controls.context_action==openings.ACTION,"reachable touch prompt "+str(id))
		await walk(h,Vector3.FORWARD,55)
		check(h.to_local(actor.global_position).z>z+.1,"native player cannot pass the closed entry "+str(id))
		await place(h,Vector3(x,.3,z+1.25))
		touch(&"context");await ticks(72)
		check(row.goal_open and not row.blocked and is_equal_approx(b.rotation.y,row.opened),"touch opens original leaf at real hinge "+str(id))
		check(ray(h,x,1.22,z)==null,"native entry aperture clear when open "+str(id))
		if id==0:check(not openings.leaves[1].goal_open and not openings.leaves[2].goal_open,"other home and glass remain independent")
		await walk(h,Vector3.FORWARD,67)
		check(h.to_local(actor.global_position).z<z-.70,"ordinary walking enters home without teleport "+str(id))
		await place(h,Vector3(x,.3,z-.05))
		# Standing in the swing blocks closing without pushing or clipping.
		var before:=actor.global_position
		touch(&"context");await ticks(72)
		check(row.blocked and not row.moving and not row.goal_open and actor.global_position.distance_to(before)<.055,"obstruction holds without pushing player "+str(id))
		await place(h,Vector3(x,.3,z+1.25))
		if not row.goal_open:touch(&"context");await ticks(72)
		if row.goal_open:touch(&"context");await ticks(72)
		check(not row.goal_open and not row.blocked and is_equal_approx(b.rotation.y,row.closed),"safe reset after leaving swing "+str(id))
	var sash:Dictionary=openings.leaves[2]
	var b:=sash.body as AnimatableBody3D;var h:=b.get_parent_node_3d()
	await place(h,Vector3(2.79,.31,6.76))
	check(ray(h,2.78,1.84,5.4)==b and ray(h,3.60,1.84,5.4)==h.get_node("Static"),"both original glass halves block when shut")
	check(openings.candidate==2,"left casement has local touch prompt")
	touch(&"context");await ticks(70)
	check(sash.goal_open and not sash.blocked and is_equal_approx(b.rotation.y,sash.opened),"original left glass swings outward")
	check(ray(h,2.78,1.84,5.4)==null and ray(h,3.60,1.84,5.4)==h.get_node("Static"),"left aperture clears; untouched neighboring pane remains solid")
	check(not openings.is_physics_processing() and openings._busy.is_empty(),"no hinge simulation while stationary")
	var angle:=b.rotation.y
	await place(h,Vector3(155.,.3,155.))
	check(not b.can_process() and s.visit_controls.context_action!=openings.ACTION,"far physics sleeps and no stale action")
	await place(h,Vector3(2.79,.31,6.76))
	check(b.can_process() and is_equal_approx(b.rotation.y,angle),"revisit restores same hinge state")
	await stream_interruption()
	await level_entry()
	print("SOLO_OPENINGS ",checks-failures,"/",checks)
	await finish()


func level_entry()->void:
	var row:Dictionary=openings.leaves[3]
	var body:=row.body as AnimatableBody3D
	var house:=body.get_parent_node_3d()
	var z:=-5.12
	await place(house,Vector3(0,.10,z-1.25))
	check(row.address==122 and house.get_meta(&"orom_address")==122 and ray(house,0.,1.13,z)==body,"№122 original level entrance installed at its opposite-facing jamb")
	check(ray(house,.55,1.13,z)==body,"refitted solid leaf reaches the far side of the aperture")
	await walk(house,Vector3.BACK,45)
	check(house.to_local(actor.global_position).z<z-.10 and actor.is_on_floor(),"closed №122 blocks the real capsule on the level approach")
	await place(house,Vector3(0,.10,z-1.25))
	check(openings.candidate==3 and c.context_action==openings.ACTION,"reachable №122 entry via actual HUD")
	touch(&"context");await ticks(66)
	check(row.goal_open and not row.blocked and ray(house,0.,1.13,z)==null,"native tap clears both mesh and contact out of the way")
	await walk(house,Vector3.BACK,64)
	check(house.to_local(actor.global_position).z>z+.74 and actor.is_on_floor(),"normal walking enters level home")
	await place(house,Vector3(0,.10,z+.06))
	var before:=actor.global_position
	touch(&"context");await ticks(66)
	check(row.blocked and not row.moving and actor.global_position.distance_to(before)<.045,"inside actor in arc stops closing without displacement")
	await place(house,Vector3(.32,.10,z+1.32))
	if not row.goal_open:touch(&"context");await ticks(66)
	check(row.goal_open and not row.blocked and is_equal_approx(body.rotation.y,row.opened),"inside prompt can release the obstructed leaf")
	await walk(house,Vector3.FORWARD,66)
	check(house.to_local(actor.global_position).z<z-.72 and actor.is_on_floor(),"normal walking exits without teleport or added threshold")
	await place(house,Vector3(0,.10,z-1.25))
	touch(&"context");await ticks(66)
	check(not row.goal_open and not row.blocked and ray(house,0.,1.13,z)==body,"reclosing restores physical aperture without a stuck prompt")
	# With the shape restored, a second opening attempt must stop for real
	# dynamic cargo; no phantom blockers from the refit or fixed jamb.
	touch(&"context");await ticks(66)
	var crate:=RigidBody3D.new();crate.collision_layer=8;crate.collision_mask=1;crate.freeze=true
	var hull:=CollisionShape3D.new()
	var box:=BoxShape3D.new();box.size=Vector3(.29,.48,.29);hull.shape=box;crate.add_child(hull)
	house.add_child(crate);crate.position=Vector3(.0,.30,z+.43)
	await ticks(10)
	touch(&"context");await ticks(66)
	check(row.blocked and crate.position.is_equal_approx(Vector3(.0,.30,z+.43)),"cargo within the sweep blocks physical door and is not pushed")
	crate.queue_free()

func stream_interruption()->void:
	var row:Dictionary=openings.leaves[3]
	var body:=row.body as AnimatableBody3D
	var house:=body.get_parent_node_3d()
	var z:=-5.12
	var exterior:=Vector3(0,.10,z-1.25)
	var interior:=Vector3(.32,.10,z+1.32)
	# A real walk cannot cross the streaming radius during one brief leaf
	# motion. Stage the actor outside coverage to exercise the existing stream
	# lifecycle; never relocate the actor through the opening itself.
	var outside_coverage:=Vector3(155.,.1,155.)
	await place(house,exterior)
	check(openings.candidate==3 and c.context_label=="Дар: кушодан","№122 closed leaf offers opening")
	touch(&"context");await ticks(9)
	var parked_opening:=body.rotation.y
	check(row.moving and not is_equal_approx(parked_opening,row.closed) and not is_equal_approx(parked_opening,row.opened),"actual touch starts the original leaf moving")
	await place(house,outside_coverage)
	check(not body.can_process() and not openings.is_physics_processing() and openings._busy.is_empty() and c.context_action!=openings.ACTION,"stream interruption removes idle work and stale prompt")
	await place(house,exterior)
	await ticks(70)
	check(body.can_process() and is_equal_approx(body.rotation.y,parked_opening) and not row.moving,"waking an interrupted opening does not swing without touch")
	check(openings.candidate==3 and c.context_label=="Дар: идомаи кушодан","outside prompt offers to finish opening, not to close")
	touch(&"context");await ticks(70)
	check(row.goal_open and not row.blocked and is_equal_approx(body.rotation.y,row.opened) and ray(house,0.,1.13,z)==null,"explicit resume finishes opening with native aperture clear")
	await walk(house,Vector3.BACK,64)
	check(house.to_local(actor.global_position).z>z+.74 and actor.is_on_floor(),"after resume the actual actor enters on foot")
	await place(house,interior)
	check(openings.candidate==3 and c.context_label=="Дар: пӯшидан","inside prompt for fully open leaf remains closing")
	touch(&"context");await ticks(9)
	var parked_closing:=body.rotation.y
	check(row.moving and not is_equal_approx(parked_closing,row.opened) and not is_equal_approx(parked_closing,row.closed),"inside touch starts closing the same leaf")
	await place(house,outside_coverage)
	await place(house,interior)
	await ticks(70)
	check(body.can_process() and is_equal_approx(body.rotation.y,parked_closing) and not row.moving,"wake from inside preserves interrupted closing pose")
	check(openings.candidate==3 and c.context_label=="Дар: идомаи пӯшидан","inside prompt offers explicit continuation of closing")
	touch(&"context");await ticks(70)
	check(not row.goal_open and not row.blocked and is_equal_approx(body.rotation.y,row.closed) and ray(house,0.,1.13,z)==body,"explicit resume closes the real leaf and restores obstacle")
	await walk(house,Vector3.FORWARD,64)
	check(house.to_local(actor.global_position).z>z+.10 and actor.is_on_floor(),"actual actor cannot go through the restored obstacle from inside")
