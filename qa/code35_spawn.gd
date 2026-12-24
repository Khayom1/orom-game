extends SceneTree
var bad:=0
var checks:=0
func ck(ok:bool,what:String)->bool:
	checks+=1
	if not ok:bad+=1
	print("SPAWN35_","PASS " if ok else "FAIL ",what)
	return ok
func ticks(n:int)->void:
	for i in n:await physics_frame
func button(g:Node,key:String)->Button:return g.find_child(key,true,false) as Button
func tap(g:Node,key:String)->bool:
	var b:=button(g,key)
	if b==null or not b.is_visible_in_tree():return false
	var pos:=b.get_global_rect().get_center()
	for down:bool in [true,false]:
		var e:=InputEventScreenTouch.new()
		e.index=0;e.position=pos;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events()
		await process_frame;await process_frame
	return true
func _initialize()->void:run.call_deferred()
func run()->void:
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await ticks(6)
	var g:=current_scene
	if not ck(is_instance_valid(g) and is_instance_valid(button(g,"SpawnPanj")),"stock title has both named spawn controls"):quit(1);return
	var is_y:bool="--test-village" in OS.get_cmdline_user_args()
	ck(button(g,"SpawnPanj").button_pressed and not button(g,"SpawnYozgand").button_pressed,"Panj is selected by default")
	if is_y:await tap(g,"SpawnYozgand")
	ck(g.menu.solo_start==(&"yozgand" if is_y else &"panj"),"location binding after native touch")
	ck(await tap(g,"SoloButton"),"launched Solo from stock touch controls")
	for i in 1800:
		await physics_frame
		if is_instance_valid(g.session) and not g._loading and g.mount_stage=="ready" and is_instance_valid(g.session.fleet) and g.session.fleet.parking_ready and (is_y or is_instance_valid(g.session.fleet.panj_bmw)):break
	var s:CanvasLayer=g.session
	if not ck(is_instance_valid(s) and g.mount_stage=="ready" and is_instance_valid(s.visitor),"loaded real district"):quit(1);return
	var f:Node3D=s.fleet
	var at:Vector3=s.visitor.global_position
	print("SPAWN35 spawn ",at," local panj ",s.world.panj.to_local(at)," fleet ",f.cars.size()," ",f.failures)
	ck(f.failures.is_empty() and f.original_roster_intact(),"no blocked stalls and original car identities kept")
	if is_y:
		ck(at.distance_to(s.world.arrival_marker())<1.,"village road spawn in native scene")
		ck(f.cars.size()==4,"village garage unchanged")
		# Fast travel ONLY for testing what happens if a village player later
		# reaches Panj. First location above came solely from real UI selection.
		var entry:Vector3=s.world.panj.to_global(Vector3(29.25,.14,-89.))
		s.world.set_visit_focus(entry)
		while not s.world.panj.built:await process_frame
		s.visitor.global_position=entry
		s.visitor.last_safe_position=entry
		s.visitor.reset_motion()
		for i in 1600:
			await physics_frame
			if f._panj_extra>=2:break
		ck(f.original_roster_intact() and f.cars.size()==7 and f._panj_extra==2,"arriving from Yozgand gives the same Panj trio without removing village cars")

	else:
		ck(at.distance_to(s.world.panj.to_global(Vector3(29.25,.14,-89.)))<1.,"new player naturally materialized in Panj without test teleport")
		ck(s.visitor.is_on_floor(),"spawn actually grounded after physics")
		var nearby:Array=[]
		var models:Array=[]
		for car:RigidBody3D in f.cars:
			print("SPAWN35 car ",car.model_key," at ",s.world.panj.to_local(car.global_position)," from spawn ",at.distance_to(car.global_position))
			if at.distance_to(car.global_position)<15:
				nearby.append(car);models.append(car.model_key)
		ck(models.size()==3 and models.has("opel_astra_g") and models.has("bmw_m5_cs") and models.has("toyota_corolla_s_2012"),"exactly three different real drivable cars near the new player")
		for car:RigidBody3D in nearby:
			var door:Vector3=f.door_position(car,0)
			s.visitor.global_position=Vector3(door.x,s.world.visit_floor_at(door.x,door.z)+.065,door.z)
			s.visitor.last_safe_position=s.visitor.global_position;s.visitor.reset_motion()
			await ticks(10)
			if not ck(f.selected==car and f.selected_seat==0 and s.visit_controls.context_action==&"district_vehicle_enter","reachable driver door "+car.model_key):continue
			s.visit_controls._activate(&"context");await ticks(6)
			ck(f.is_driver() and f.current==car,"HUD grants real driving "+car.model_key)
			s.visit_controls._activate(&"reverse");s.visit_controls._activate(&"range_d") # Explicit P -> D on boarding.
			await ticks(20)
			var av:Node3D=s.visitor.avatar
			ck(av._drive_weight>.99 and av._grip_bases.size()==2,"both real IK grips active "+car.model_key)
			var p0:Vector3=car.to_local(av._drive_targets[0])
			s.visit_controls.keyboard_keys[KEY_A]=true;await ticks(28)
			s.visit_controls.keyboard_keys.erase(KEY_A)
			ck(car.to_local(av._drive_targets[0]).distance_to(p0)>.01,"actual chassis steering moves wrist "+car.model_key)
			for lr:int in 2:
				var hand:int=av.skeleton.find_bone("Bip01 "+["R","L"][lr]+" Hand")
				var at_hand:Vector3=(av.skeleton.global_transform*av.skeleton.get_bone_global_pose(hand)).origin
				ck(at_hand.distance_to(av._drive_targets[lr])<.035,"native wrist reaches rim target "+car.model_key+str(lr)+" m="+str(at_hand.distance_to(av._drive_targets[lr])))
			s.visit_controls.keyboard_keys[KEY_W]=true;await ticks(34);s.visit_controls.keyboard_keys.erase(KEY_W)
			ck(car.get_longitudinal_speed_mps()>.13,"wheels move on real ground "+car.model_key)
			s.visit_controls.keyboard_keys[KEY_SPACE]=true;await ticks(110);s.visit_controls.keyboard_keys.erase(KEY_SPACE)
			s.visit_controls._activate(&"exit_vehicle");await ticks(9)
			ck(not f.aboard,"safe exit "+car.model_key)
	var stop:=Time.get_ticks_msec()+5000
	while g.menu.last_perf_sample.is_empty() and Time.get_ticks_msec()<stop:await process_frame
	ck(not g.menu.last_perf_sample.is_empty(),"real 3-second gameplay sample available locally")
	g.return_to_menu();await ticks(5)
	ck(await tap(g,"SettingsButton") and g.menu.page=="settings","settings retained")
	ck(is_instance_valid(g.find_child("LastGameplaySample",true,false)),"local measurement displayed only in settings")
	print("SPAWN35_DONE ",checks-bad,"/",checks)
	quit(1 if bad else 0)
