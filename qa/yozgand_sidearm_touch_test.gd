extends SceneTree
## Test through the stock title and root touchscreen. Never load games into a real profile.
## --capture-only uses a software/real renderer and saves same-view images in user://.
const ICON := &"prop_icon"
const FIRE := &"prop_use"
const AIM := &"prop_aim"
const REFILL := &"prop_refill"
const HIDDEN := 0
const DRAW := 1
const READY := 2
const RELOAD := 4
const LOWER := 5
var checks := 0
var failures := 0
var game: Node
var s: CanvasLayer
var c: Control
var prop: Node

func _initialize()->void:
	if OS.get_cmdline_user_args().has("--capture-only") and DisplayServer.get_name()!="headless":
		RenderingServer.set_render_loop_enabled(false)
	run.call_deferred()

func check(ok:bool, label:String)->bool:
	checks+=1
	if ok: print("PASS ",label)
	else:
		failures+=1
		printerr("FAIL ",label)
	return ok

func frames(n:int)->void:
	for _i in n: await process_frame

func screen(p:Vector2,down:bool,index:int=2,cancelled:bool=false)->void:
	var e:=InputEventScreenTouch.new()
	e.position=p;e.index=index;e.pressed=down;e.canceled=cancelled
	Input.parse_input_event(e);Input.flush_buffered_events()

func at(action:StringName)->Vector2:
	var buttons:Dictionary=c.action_centers()
	return (Vector2(buttons[action])/Vector2(c.viewport_size())*Vector2(root.size)) if buttons.has(action) else Vector2(-100,-100)

func touch(action:StringName)->bool:
	if not c.action_centers().has(action):
		check(false,"missing actual HUD input "+str(action));return false
	var p:=at(action)
	screen(p,true);screen(p,false)
	return true

func title_button(id:String)->bool:
	var b:=game.find_child(id,true,false) as BaseButton
	if not is_instance_valid(b) or not b.is_visible_in_tree() or b.disabled:return false
	var p:=root.get_final_transform()*b.get_global_rect().get_center()
	screen(p,true,0);await frames(1);screen(p,false,0);await frames(2)
	return true

func mount()->bool:
	for _i in 1400:
		await process_frame
		if is_instance_valid(game.session) and not game._loading and game.session.active() and game.session.fleet.parking_ready and game.session.visit_controls.enabled:
			s=game.session;c=s.visit_controls
			return true
	return false

func hidden_controls()->bool:
	var a:Dictionary=c.action_centers()
	return not a.has(AIM) and not a.has(FIRE) and not a.has(REFILL) and not c.prop_ready and not c.prop_aimed

func caption_does_not_capture(ink:Rect2)->bool:
	var screen := Rect2(Vector2.ZERO,c.viewport_size())
	if not ink.has_area() or not screen.encloses(ink):return false
	for point:Vector2 in [ink.position,ink.get_center(),ink.end,Vector2(ink.end.x,ink.position.y),Vector2(ink.position.x,ink.end.y)]:
		if c._action_at(point)!=&"":return false
	return true

func no_equip()->bool:
	return prop.phase==HIDDEN and (not is_instance_valid(prop.view) or not prop.view.visible) and hidden_controls()

func phase_is(value:int,limit:int=140)->bool:
	for _i in limit:
		if prop.phase==value:return true
		await process_frame
	return prop.phase==value

func snapshot(name:String)->void:
	if DisplayServer.get_name()=="headless":
		check(false,"--capture-only requires an actual renderer");return
	for _i in 3:
		s.viewport.render_target_update_mode=SubViewport.UPDATE_ONCE
		await process_frame
		RenderingServer.force_draw(false)
		await process_frame
	var image:=root.get_texture().get_image()
	check(is_instance_valid(image) and not image.is_empty() and image.save_png("user://"+name+".png")==OK,"saved rendered stock viewport "+name)
	print("IMAGE ",ProjectSettings.globalize_path("user://"+name+".png"))

func leave()->void:
	game.return_to_menu()
	await frames(6)

func finish()->void:
	if is_instance_valid(game):game.queue_free()
	await frames(4)
	print("SOLO_ACCESSORY_QA ",checks-failures,"/",checks)
	quit(1 if failures else 0)

func decor_fixture()->void:
	# Deterministic avatar and scenery coordinates, in this game's authored yard.
	# The only removable things are deliberately configured decorative game objects.
	var depot:Node3D=prop.decorative_props
	var bowl:=depot.get_node_or_null("DiscardedTurquoisePlanter") as StaticBody3D
	if not check(is_instance_valid(bowl),"authored planter present in stock yard"):return
	var actor:CharacterBody3D=s.visitor
	var pos:=depot.to_global(Vector3(-4.05,.06,1.40))
	pos.y=s.world.visit_floor_at(pos.x,pos.z)+.06
	actor.global_position=pos;actor.last_safe_position=pos;actor.reset_motion()
	s.world.set_visit_focus(pos)
	await frames(12)
	var cam:Camera3D=actor.camera
	var center:=bowl.global_position+Vector3.UP*.22
	var direction:Vector3=cam.global_position.direction_to(center)
	actor.yaw=atan2(-direction.x,-direction.z)
	actor.pitch=asin(direction.y)
	await frames(50)
	var projection:Vector2=cam.unproject_position(center)
	var deviation:float=projection.distance_to(s.viewport.get_visible_rect().size*.5)
	check(deviation<9.0,"decor fixture aligns an authored planter in the stock first-person view")
	touch(ICON)
	if not check(await phase_is(READY),"fresh icon draw in yard"):return
	var barrier:=StaticBody3D.new()
	barrier.name="QAOnlyOrdinaryBox"
	barrier.collision_layer=1
	var col:=CollisionShape3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(.85,.85,.85);col.shape=box
	barrier.add_child(col);s.world.add_child(barrier)
	barrier.global_position=cam.global_position.lerp(center,.48)
	await frames(4)
	touch(FIRE);await frames(16)
	check(is_instance_valid(bowl) and not bowl.is_queued_for_deletion() and is_instance_valid(barrier) and get_nodes_in_group(&"orom_curated_breakable").size()==3,"ordinary untagged occluder remains; decor behind it is not touched")
	barrier.queue_free();await frames(3)
	touch(FIRE);await frames(4)
	check(not is_instance_valid(bowl) and get_nodes_in_group(&"orom_curated_breakable").size()==2,"a normal HUD tap removes only the unblocked authored planter")
	var chips:=depot.get_node_or_null("LooseGlazeChips") as MultiMeshInstance3D
	check(is_instance_valid(chips) and chips.multimesh.instance_count==6,"only transient visual chips are created")
	await frames(65)
	check(not is_instance_valid(chips) and get_nodes_in_group(&"orom_curated_breakable").size()==2,"chips expire without restoring or damaging adjacent articles")
	touch(ICON);await phase_is(HIDDEN)

func driver_fixture()->void:
	var f:Node3D=s.fleet
	var actor:CharacterBody3D=s.visitor
	var car:RigidBody3D=f.cars[0]
	var target:Vector3=f.door_position(car,0)
	target.y=s.world.visit_floor_at(target.x,target.z)+.055
	actor.global_position=target;actor.last_safe_position=target;actor.reset_motion()
	s.world.set_visit_focus(target)
	await frames(12)
	touch(ICON)
	if not check(await phase_is(READY),"ready on foot at the parked vehicle"):return
	touch(AIM);await frames(2)
	touch(&"context");await frames(8)
	check(f.aboard and no_equip() and not c.action_centers().has(ICON),"boarding the stock vehicle holsters and hides accessory")
	if f.aboard:
		touch(&"exit_vehicle");await frames(18)
		check(not f.aboard and no_equip() and c.action_centers().has(ICON),"exiting the car never redraws without a new icon tap")

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg") or FileAccess.file_exists("user://orom-startup-stage.txt"):
		printerr("Use a fresh XDG_DATA_HOME.");quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(is_instance_valid(game) and game.mobile_startup_profile,"Android-safe title"):await finish();return
	if not check(await title_button("SoloButton") and await mount(),"touch title → full stock Solo"):await finish();return
	prop=s.get("sidearm")
	if not check(is_instance_valid(prop),"Solo controller exists"):await finish();return
	var baseline:Array[StringName]=[&"camera",&"phone",&"jump",&"context",&"secondary",ICON,&"solo_punch"]
	var ordinary:Dictionary=c.action_centers()
	check(ordinary.size()==baseline.size() and ordinary.has_all(baseline),"ordinary HUD retains stock actions, unarmed punch and equip icons")
	check(no_equip() and not is_instance_valid(prop.view),"no visible, preloaded, or ready accessory at spawn")
	check(c._prop_name_layout().is_empty(),"holstered Solo has no equipment label")
	if not check(ordinary.has(ICON),"equip icon available on foot"):await finish();return
	if not s.visitor.first_person:touch(&"camera");await frames(4)
	check(s.visitor.first_person and no_equip(),"camera switch cannot draw")
	var taking:=OS.get_cmdline_user_args().has("--capture-only")
	if taking:
		await frames(36)
		await snapshot("01-holstered")
	var p:=at(ICON);var sky:=Vector2(root.size)*Vector2(.59,.36)
	screen(sky,true);screen(sky,false)
	screen(p,true);screen(p,false,2,true)
	screen(p,true)
	var drag:=InputEventScreenDrag.new();drag.index=2;drag.position=sky
	Input.parse_input_event(drag);Input.flush_buffered_events()
	screen(sky,false);await frames(3)
	check(no_equip(),"world tap, canceled icon touch, dragged-off icon do not draw")
	screen(p,true);await frames(2)
	check(no_equip(),"press without completed tap leaves accessory hidden")
	screen(p,false);await frames(6)
	if not check(prop.phase==DRAW and is_instance_valid(prop.view),"icon release starts distinct draw phase"):await finish();return
	check(hidden_controls() and prop.view.visible and prop.view._draw>0.0 and prop.view._draw<1.0,"mesh passes through intermediate draw pose; no aim or fire")
	if not check(await phase_is(READY),"draw animation finishes into ready"):await finish();return
	check(prop.view._draw>=1. and c.prop_equipped and c.prop_ready and not c.prop_aimed,"completed animation before actions; not aimed")
	check(c.action_centers().has_all([ICON,FIRE,AIM,REFILL]),"only armed HUD exposes aim, action and count text hit target")
	check(c._prop_name_layout().get("text","")=="Макаров","equipped Solo shows the actual game prop name")
	if taking:await snapshot("02-equipped")
	touch(AIM);await frames(3)
	check(prop.aimed and c.prop_aimed,"dedicated aim icon toggles reticle")
	if taking:
		await frames(12);await snapshot("03-aimed")
		await finish();return
	touch(AIM);await frames(2)
	check(not prop.aimed and not c.prop_aimed,"same icon dismisses reticle")
	for size in [Vector2i(960,540),Vector2i(2340,1080),Vector2i(1280,720)]:
		root.size=size;await frames(4)
		var all_ok:=true
		for action in [ICON,AIM,FIRE,REFILL]:
			var local:Vector2=c.action_centers()[action]
			all_ok=all_ok and Rect2(Vector2.ZERO,c.viewport_size()).has_point(local) and c._action_at(local)==action
		check(all_ok,"native hit regions remain distinct and on-screen at "+str(size))
		var name_layout:Dictionary=c._prop_name_layout()
		var k:float=c.control_scale()
		var ink:Rect2=name_layout.get("ink",Rect2())
		var icon:Vector2=c.action_centers()[ICON]
		check(caption_does_not_capture(ink) and ink.end.x<icon.x-36.0*k,"name fits without a new touch control at "+str(size))
		var regular_scale:float=c.touch_scale
		c.touch_scale=regular_scale*1.30
		var large_ink:Rect2=c._prop_name_layout().get("ink",Rect2())
		var large_icon:Vector2=c.action_centers()[ICON]
		check(caption_does_not_capture(large_ink) and large_ink.end.x<large_icon.x-36.0*c.control_scale(),"name remains separate with enlarged controls at "+str(size))
		c.touch_scale=regular_scale
		touch(ICON);await phase_is(HIDDEN)
		var q:=at(ICON);screen(q,true);await frames(2)
		check(no_equip(),"unreleased equip stays hidden at "+str(size))
		screen(q,false);await frames(4)
		check(prop.phase==DRAW and hidden_controls() and await phase_is(READY),"completed icon tap animates and unlocks actions at "+str(size))
	var close_view:Camera3D=s.visitor.camera
	var original_fov:float=close_view.fov
	var cap:int=prop.charges
	check(cap>1 and cap==prop.CAPACITY,"finite gameplay meter at capacity")
	touch(FIRE);await frames(3)
	check(prop.charges==cap-1,"one tap consumes one fictional charge")
	touch(AIM);await frames(2)
	check(c.prop_aimed and close_view.fov<original_fov,"aim narrows framing on existing player camera")
	touch(REFILL);await frames(3)
	check(not c.prop_aimed and is_equal_approx(close_view.fov,original_fov),"refill clears aim and restores original framing")
	check(prop.phase==RELOAD and prop.charges==cap-1 and not c.action_centers().has(AIM) and not c.action_centers().has(FIRE),"explicit refill stages an animation with use hidden")
	var token:=prop.view.get_node("Illustration/RefillToken") as MeshInstance3D
	var a:Vector3=token.position
	await frames(14)
	check(token.position.distance_to(a)>.01,"visible token animates during refill")
	check(await phase_is(READY) and prop.charges==cap,"first refill restores full meter")
	for cycle in 2:
		for count in cap:
			touch(FIRE);await frames(15)
			if count<cap-1 and prop.charges!=cap-1-count:check(false,"sequential charge "+str(count))
		check(prop.charges==0 and prop.phase==RELOAD,"empty meter enters refill cycle "+str(cycle))
		check(await phase_is(READY) and prop.charges==cap,"unlimited reserve restores full meter cycle "+str(cycle))
	touch(ICON);await frames(2)
	check(prop.phase==LOWER and hidden_controls(),"second icon tap animates lowering, hides additional controls immediately")
	check(await phase_is(HIDDEN) and no_equip(),"lowering finishes without auto-draw")
	touch(ICON);await frames(2);touch(&"phone");await frames(4)
	check(s.handset.is_out() and no_equip() and not c.action_centers().has(ICON),"stock phone interrupts draw")
	check(c._prop_name_layout().is_empty(),"phone HUD has no equipment label")
	touch(&"phone");await frames(45)
	check(no_equip() and c.action_centers().has(ICON),"pocketing phone does not re-equip")
	touch(ICON);await phase_is(READY)
	touch(FIRE);await frames(3);touch(REFILL);await frames(4)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(no_equip(),"background cancels in-flight refill and visuals")
	var pending:int=prop.charges
	screen(p,true);screen(p,false);await frames(75)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await frames(8)
	check(no_equip() and prop.charges==pending,"resume never replays delayed action, reload or draw")
	touch(ICON);await phase_is(READY)
	touch(AIM);await frames(2)
	s._show_options(true);await frames(3)
	check(not c.prop_aimed and is_equal_approx(close_view.fov,original_fov),"pause/options interrupt restores original camera FOV")
	check(no_equip() and not c.action_centers().has(ICON),"opening options retires held accessory")
	s._show_options(false);await frames(3)
	touch(ICON);await phase_is(READY)
	s._set_clean_view(true);await frames(3)
	check(no_equip() and not c.action_centers().has(ICON),"clean scenery view hides entire feature")
	s._set_clean_view(false);await frames(3)
	check(no_equip(),"returning HUD still requires another icon tap")
	var parts:=get_nodes_in_group(&"orom_curated_breakable")
	check(parts.size()==3,"only three curated pieces of station decor opt in")
	for part in parts:
		check(part is StaticBody3D and prop.decorative_props.is_ancestor_of(part) and part.has_method(&"try_break_prop"),"decor opt-in is local static object "+str(part.name))
	check(not s.visitor.is_in_group(&"orom_curated_breakable") and not s.fleet.cars[0].is_in_group(&"orom_curated_breakable"),"player and fleet are outside decor interactions")
	await decor_fixture()
	await driver_fixture()
	await leave()
	game.lan.bind_address="127.0.0.1";game.lan.session_port=27971
	if not check(await title_button("FriendButton") and await title_button("HostButton") and await title_button("LobbyStartButton") and await mount(),"stock local host room starts"):await finish();return
	check(s.lan_role=="host" and not is_instance_valid(s.get("sidearm")) and not c.action_centers().has(ICON) and not c.action_centers().has(&"solo_punch"),"network session cannot create Solo controller or equip icon")
	screen(p,true);screen(p,false);await frames(4)
	check(get_nodes_in_group(&"orom_curated_breakable").is_empty() and s.find_child("HandheldPropView",true,false)==null,"stale Solo icon touch does not spawn network effects")
	check(get_nodes_in_group(&"orom_solo_reactive").is_empty(),"network session has no Solo loose cargo bodies")
	await leave();await finish()
