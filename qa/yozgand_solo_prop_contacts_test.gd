extends SceneTree
## Stock Solo, one actual touch per action. Tests the allowlisted decoration
## contract and the physical screen -> subviewport -> physics path, not ballistics.
var checks:=0
var fails:=0
func _initialize()->void:run.call_deferred()
func ck(ok:bool,caption:String)->void:
	checks+=1
	if not ok:fails+=1;printerr("CONTACT_FAIL ",caption)
	else:print("CONTACT_PASS ",caption)
func frames(n:int)->void:
	for i in n:await physics_frame
func tap(c:Control,key:StringName)->void:
	var keys:Dictionary=c.action_centers()
	if not keys.has(key):ck(false,"visible "+str(key));return
	var point:Vector2=keys[key]*Vector2(root.size)/c.viewport_size()
	for press in [true,false]:
		var ev:=InputEventScreenTouch.new()
		ev.index=5;ev.position=point;ev.pressed=press
		Input.parse_input_event(ev);Input.flush_buffered_events()
		await frames(1)
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5)
	var game:=current_scene
	game.find_child("SoloButton",true,false).pressed.emit()
	for i in 2500:
		await physics_frame
		if is_instance_valid(game.session) and game.mount_stage=="ready" and not game._loading and game.session.fleet.parking_ready:break
	var session:CanvasLayer=game.session
	if not is_instance_valid(session) or session.game._loading:ck(false,"stock mount");quit(2);return
	var c:Control=session.visit_controls
	var w:Node=session.sidearm
	var a:CharacterBody3D=session.visitor
	var group:=get_nodes_in_group(&"orom_curated_breakable")
	ck(group.size()==3 and w.phase==0 and not is_instance_valid(w.view),"only three authored props; holstered at stock Solo spawn")
	if group.size()!=3:quit(2);return
	var target:=group[0] as StaticBody3D
	var anchor:=target.global_position
	var floor_y:float=session.world.height_local(anchor.x,anchor.z+1.8)
	var start:=Vector3(anchor.x,floor_y+.05,anchor.z+1.8)
	a.global_position=start;a.last_safe_position=start;a.velocity=Vector3.ZERO
	session.world.set_visit_focus(start)
	var cam:Camera3D=a.camera
	if not a.first_person:await tap(c,&"camera")
	await frames(35)
	# Derive the displayed direction from a photographable point on this virtual prop.
	var mark:=anchor+Vector3.UP*.22
	var v:Vector3=mark-a.pivot.global_position
	a.yaw=atan2(-v.x,-v.z);a.pitch=atan2(v.y,Vector2(v.x,v.z).length())
	await frames(45)
	ck(cam==session.viewport.get_camera_3d() and cam.is_position_in_frustum(mark),"authored article visible from stock first-person camera")
	await tap(c,&"prop_icon")
	ck(w.phase==1 and not c.action_centers().has(&"prop_use"),"release starts visible draw, no fire touch yet")
	await frames(32)
	ck(w.phase==2 and c.action_centers().has(&"prop_use"),"ready via animation signal")
	var before:float=cam.fov
	await tap(c,&"prop_aim")
	ck(w.aimed and cam.fov<before and a.first_person,"optional local zoom, existing camera preserved")
	var barrier:=StaticBody3D.new()
	var barrier_shape:=CollisionShape3D.new()
	var plate:=BoxShape3D.new()
	plate.size=Vector3(.75,.75,.15)
	barrier_shape.shape=plate;barrier.add_child(barrier_shape)
	session.world.add_child(barrier)
	barrier.global_position=cam.global_position.lerp(mark,.53)
	await frames(3)
	await tap(c,&"prop_use");await frames(15)
	ck(is_instance_valid(target) and not bool(target.used) and w.charges==w.CAPACITY-1,"solid scenery blocks authored article; one charge consumed")
	barrier.queue_free();await frames(3)
	await tap(c,&"prop_use");await frames(15)
	ck(not is_instance_valid(target) and get_nodes_in_group(&"orom_curated_breakable").size()==2 and w.charges==w.CAPACITY-2,"one tap affects exactly one whitelisted article")
	ck(session.world.get_node_or_null("CivicDestinations/waste")!=null,"rest of civic yard remains mounted")
	await tap(c,&"prop_refill");await frames(4)
	ck(w.phase==4 and w.charges==w.CAPACITY-2 and not w.aimed and is_equal_approx(cam.fov,before),"ammo text starts refill, returns ordinary FOV; no instant credit")
	session._show_options(true);await frames(78);session._show_options(false);await frames(4)
	ck(w.phase==0 and not w.view.visible and w.charges==w.CAPACITY-2 and not c.action_centers().has(&"prop_use"),"menu canceled refill; no free charge or silent redraw")
	print("SOLO_PROP_CONTACTS ",checks-fails,"/",checks)
	game.queue_free()
	await frames(4)
	quit(1 if fails else 0)
