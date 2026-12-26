extends SceneTree
## Full mounted map smoke (not an Android FPS test). Use the actual phone
## app button and actual native fleet delivery, not the fixture factory.
var checks:=0
var failed:=0
func ck(ok:bool,label:String)->bool:
	checks+=1;if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label);return ok
func ticks(n:int):
	for i in n:await physics_frame
func stop()->void:
	# Defer until the scenario stack releases its references, then use the
	# production exit and allow queued resources to retire before termination.
	_finish.call_deferred()
func _finish()->void:
	if is_instance_valid(current_scene):
		if is_instance_valid(current_scene.session):
			current_scene.return_to_menu()
			for i in 12:await process_frame
		current_scene.queue_free()
		for i in 12:await process_frame
	print("CODE38_ORDER_WORLD ",checks-failed,"/",checks);quit(1 if failed else 0)
func _initialize()->void:run.call_deferred()
func run()->void:
	root.size=Vector2i(720,480)
	if change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))!=OK:quit(2);return
	for i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var main:=current_scene
	if not is_instance_valid(main):ck(false,"actual main scene available");quit(1);return
	var solo:=main.find_child("SoloButton",true,false) as Button
	if solo==null:quit(2);return
	solo.pressed.emit()
	for i in 4200:
		await physics_frame
		if is_instance_valid(main.session) and not main._loading and main.mount_stage=="ready":break
	if not ck(is_instance_valid(main.session) and main.mount_stage=="ready","actual title mounts settled Solo world"):stop();return
	var session:CanvasLayer=main.session
	var actor:CharacterBody3D=session.visitor
	var fleet:Node3D=session.fleet
	var orders:RefCounted=fleet.orders
	if not ck(fleet.orders_enabled() and fleet.parking_ready and fleet.cars.is_empty(),"new Solo private fleet starts empty with real map alive"):stop();return
	var spawn:Vector3=actor.global_position
	session.handset.toggle()
	await ticks(12)
	var phone:Node3D=session.handset.phone
	if not ck(is_instance_valid(phone) and phone.district_order_fleet==fleet,"actual physical handset bound to active fleet"):stop();return
	var ui:Control=phone.ui
	ui.open_app("cars")
	if not ck(ui.current_app=="cars" and is_instance_valid(ui._car_order_status),"actual in-world handset opens Мошинҳо"):stop();return
	var request_button:Button
	var target_model:=OS.get_environment("OROM_ORDER_TEST_MODEL")
	if target_model.is_empty():target_model="opel_astra_g"
	var chosen_row:Dictionary=orders._row_for(target_model)
	if not ck(not chosen_row.is_empty(),"requested model is in the actual order roster"):stop();return
	var target_id:String=chosen_row.instance_id
	for button:Button in ui.content.find_children("*","Button",true,false):
		if button.text!="Фармоиш" or button.disabled:continue
		for child:Node in button.get_parent().get_children():
			if child is Label and child.text==orders.title(target_model):
				request_button=button;break
		if is_instance_valid(request_button):break
	if not ck(is_instance_valid(request_button),"actual available car has a working button"):stop();return
	request_button.pressed.emit()
	await ticks(4)
	var delivered:RigidBody3D=orders.owned(target_id)
	if not is_instance_valid(delivered):
		# A crowded spawn is a legitimate refusal. Try a nearby known
		# map position with streamed support, only for this QA scenario.
		ck("Ҷойи бехатар нест" in orders.status or "Мошин наомад" in orders.status,"busy real spawn honestly reports blocked delivery")
		for ring:float in [7.,14.,22.,35.]:
			for angle:float in [0.,45.,90.,135.,180.,225.,270.,315.]:
				var p:=spawn+Basis(Vector3.UP,deg_to_rad(angle)).z*ring
				p.y=session.world.visit_floor_at(p.x,p.z)+.07
				if not session.world.valid_visit_position(p):continue
				actor.global_position=p;actor.last_safe_position=p;actor.reset_motion();session.world.set_visit_focus(p)
				await ticks(6)
				if orders.find_delivery(actor.global_position,actor.yaw,preload("res://game/yozgand/fleet/runtime/chassis/chassis_catalog.gd").get_spec(target_model).dims).is_empty():continue
				orders.next_request=0;request_button.pressed.emit();await ticks(4)
				delivered=orders.owned(target_id)
				if is_instance_valid(delivered):break
			if is_instance_valid(delivered):break
	if not ck(is_instance_valid(delivered) and fleet.cars.size()==1 and "омад" in orders.status,"native road geography and actual factory deliver one actual selected car"):stop();return
	ck(session.world.valid_visit_position(delivered.global_position) and delivered.global_position.distance_to(actor.global_position)>=4.0,"real world position remains allowed and separated from player")
	delivered.far_visual(false)
	ck(delivered.has_near_visual() and delivered.get_node_or_null("FleetVisual")!=null and delivered.get_meta("district_seat_markers",[]).size()>=1,"actual factory registers the high detail art and native seat sockets")
	request_button.pressed.emit();await ticks(3)
	ck(fleet.cars.size()==1 and fleet.cars[0]==delivered,"second phone tap cannot duplicate world car")
	session.handset.pocket();await ticks(18)
	var door:Vector3=fleet.door_position(delivered,0)
	# Old foot-distance gate allowed reaching through thin air. The skin
	# must now reach the actual handle before an ordinary context boards.
	var away:Vector3=-delivered.global_basis.x.normalized()
	var distant:Vector3=door+away*.65
	actor.global_position=Vector3(distant.x,session.world.visit_floor_at(distant.x,distant.z)+.07,distant.z)
	actor.last_safe_position=actor.global_position;actor.reset_motion();await ticks(12)
	fleet._update_near(false)
	if ck(fleet.selected==delivered and fleet.selected_seat==0,"far handle remains in the original exterior interaction envelope"):
		session.visit_controls._activate(&"context");await ticks(65)
		ck(not fleet.aboard and fleet._entry_contact_gap>fleet.ENTRY_CONTACT_TOLERANCE,"out-of-reach animation cannot teleport player to car")
	actor.global_position=Vector3(door.x,session.world.visit_floor_at(door.x,door.z)+.07,door.z)
	actor.last_safe_position=actor.global_position;actor.reset_motion();await ticks(12)
	fleet._update_near(false)
	ck(fleet.selected==delivered and fleet.selected_seat==0 and session.visit_controls.context_action==&"district_vehicle_enter","ordinary native driver door is reachable")
	session.visit_controls._activate(&"context")
	await ticks(5)
	ck(not fleet.aboard and actor.avatar.action_name=="door","actual on-foot reach occurs before boarding")
	# Interrupt with normal movement: never attach an occupant on a stale handle.
	session.visit_controls.keyboard_keys[KEY_W]=true
	await ticks(3);session.visit_controls.keyboard_keys.erase(KEY_W)
	ck(not fleet.aboard and fleet._entry_seat==-1 and actor.avatar.action_name!="door","ordinary movement cancels pending boarding")
	await ticks(18)
	fleet._update_near(false)
	if ck(fleet.selected==delivered and fleet.selected_seat==0,"standing handle remains available before crouch test"):
		session.visit_controls._activate(&"context");await ticks(4)
		session.visit_controls._activate(&"crouch_walk");await ticks(4)
		ck(not fleet.aboard and fleet._entry_seat==-1 and actor.crouch_active(),"crouching interrupts pending entry immediately")
		session.visit_controls._activate(&"crouch_walk");await ticks(32)
	fleet._update_near(false)
	if not ck(fleet.selected==delivered and fleet.selected_seat==0,"driver handle remains reachable after interruption"):stop();return
	session.visit_controls._activate(&"context")
	await ticks(65)
	print("CODE38_ENTRY_HAND_GAP ",fleet._entry_contact_gap)
	ck(fleet._entry_contact_gap<=fleet.ENTRY_CONTACT_TOLERANCE,"normal actual hand reach passes measured tolerance")
	if ck(fleet.is_driver() and fleet.current==delivered,"ordered car boards through ordinary context and real cabin socket"):
		ck(delivered.driver_range==0,"ordered driver starts in Park")
		var driving_camera:Camera3D=session.viewport.get_camera_3d()
		var hud:Control=session.visit_controls
		var old_invert:bool=actor.invert_y;var old_sensitivity:float=actor.sensitivity
		actor.sensitivity=1.;fleet._look=Vector2.ZERO;actor.invert_y=false;hud.look_delta=Vector2(0,50)
		fleet._update_camera(0.)
		ck(absf(fleet._look.y+.11)<.0001,"driver camera consumes scaled vertical drag")
		fleet._look=Vector2.ZERO;actor.invert_y=true;hud.look_delta=Vector2(0,50)
		fleet._update_camera(0.)
		ck(absf(fleet._look.y-.11)<.0001,"driver camera respects inverted vertical preference")
		actor.invert_y=old_invert;actor.sensitivity=old_sensitivity;fleet._look=Vector2.ZERO
		hud._activate(&"phone");await ticks(65)
		var seated_phone:Node3D=session.handset.phone
		ck(is_instance_valid(seated_phone) and seated_phone.is_open and seated_phone.model.visible and session.viewport.get_camera_3d()==driving_camera and not hud.phone_focus,"driver draws actual handset without camera takeover")
		hud._activate(&"camera");await ticks(18)
		ck(is_instance_valid(seated_phone) and hud.phone_focus and session.viewport.get_camera_3d()==seated_phone.focus_camera,"explicit camera control opens phone view")
		hud._activate(&"phone");await ticks(55)
		ck(not hud.phone_focus and session.viewport.get_camera_3d()==driving_camera and fleet.is_driver(),"pocketing handset restores actual driver viewpoint")

		session.visit_controls._activate(&"reverse")
		session.visit_controls._activate(&"range_d")
		ck(delivered.driver_range==1 and session.visit_controls.selected_range==1,"actual HUD range selector engages Drive")
		session.visit_controls.keyboard_keys[KEY_W]=true
		await ticks(120);session.visit_controls.keyboard_keys.erase(KEY_W)
		print("WORLD_DRIVE speed_mps=",delivered.get_longitudinal_speed_mps()," running=",delivered.driver_engine_running()," range=",delivered.driver_range," at=",delivered.global_position)
		ck(delivered.get_longitudinal_speed_mps()>.2 and delivered.driver_engine_running(),"ordered world car drives through actual HUD input")
		session.visit_controls.keyboard_keys[KEY_SPACE]=true
		for i in 300:
			await physics_frame
			if delivered.linear_velocity.length()<.25:break
		session.visit_controls.keyboard_keys.erase(KEY_SPACE)
		session.visit_controls._activate(&"reverse")
		session.visit_controls._activate(&"range_p")
		# The light switch belongs to the car, not to the driver HUD.
		hud._activate(&"lights");await ticks(3)
		hud._activate(&"lights");await ticks(3)
		var selected_beam:int=delivered.get_meta(&"beam_mode",0)
		ck(selected_beam==2 and hud.beam_mode==2,"actual HUD selects high beam before exit")
		var left:=delivered.get_node_or_null("DistrictBeamLeft") as SpotLight3D
		var right:=delivered.get_node_or_null("DistrictBeamRight") as SpotLight3D
		# Simulate the old on-foot pivot preserving a pre-drive bearing:
		# placing the new camera must not show that stale bearing for a frame.
		var retained_pitch:float=actor.pitch
		actor.pivot.rotation.y=actor.yaw+PI
		session.visit_controls._activate(&"exit_vehicle")
		ck(not fleet.aboard and absf(angle_difference(actor.pivot.rotation.y,actor.yaw))<deg_to_rad(1.) and absf(actor.pivot.rotation.x-retained_pitch)<.001,"exit camera matches intended facing and pitch in the event tick")
		await ticks(15)
		ck(not fleet.aboard and actor.enabled and session.world.valid_visit_position(actor.global_position),"normal HUD exit returns actor to valid ground")
		ck(selected_beam==2 and delivered.get_meta(&"beam_mode",0)==selected_beam and is_instance_valid(left) and is_instance_valid(right) and left.is_visible_in_tree() and right.is_visible_in_tree() and delivered._art.get("beam_level",0)==selected_beam and not delivered.get_meta(&"service_stops_lit",false),"parked car keeps selected high beam and tail running lights, releases brake lights")
		delivered.far_visual(true);await ticks(3)
		ck(delivered.get_meta(&"beam_mode",0)==selected_beam and left.is_visible_in_tree() and right.is_visible_in_tree() and delivered._art.get("beam_level",0)==selected_beam,"parked beam stays on after far LOD")
		delivered.far_visual(false);await ticks(3)
		ck(delivered._art.get("beam_level",0)==selected_beam,"parked beam stays on after near LOD")
		# Standing capsule must include full head clearance, not 6 cm less.
		var ground:Vector3=actor.global_position
		ground.y=session.world.visit_floor_at(ground.x,ground.z)
		if ck(fleet._standing_check(ground),"real standing position has clearance before adding test lintel"):
			var ceiling:=StaticBody3D.new()
			var shape:=CollisionShape3D.new()
			var box:=BoxShape3D.new();box.size=Vector3(.8,.14,.8);shape.shape=box
			ceiling.add_child(shape);session.world.add_child(ceiling)
			ceiling.global_position=ground+Vector3.UP*1.82
			await ticks(3)
			ck(not fleet._standing_check(ground),"low 1.75 m lintel rejects full-height standing capsule")
			ceiling.global_position=ground+Vector3.UP*1.95
			await ticks(3)
			ck(fleet._standing_check(ground),"higher lintel leaves safe standing clearance")
			ceiling.queue_free()
	stop()
