extends "res://qa/yozgand_solo_walk_recovery_test.gd"
## Uses the actual Title→Solo actor, real native floor and rig. The low beam
## is explicitly a temporary clearance fixture (the map is not modified).
var hud:Control
var beam:StaticBody3D
const X:=-520.
const START_Z:=-534.
const NEAR_Z:=-532.25
const MID_Z:=-530.
const FAR_Z:=-526.
var ceiling:=0.

func capsule()->CapsuleShape3D:return actor.collision_shape.shape as CapsuleShape3D
func point(z:float)->Vector3:return Vector3(X,s.world.visit_floor_at(X,z)+.15,z)
func tap_named(action:StringName,cancel:=false,drag_off:=false)->bool:
	var centers:Dictionary=hud.action_centers()
	if not centers.has(action):return false
	var p:Vector2=centers[action]
	var e:=InputEventScreenTouch.new()
	e.index=41;e.position=root.get_final_transform()*p;e.pressed=true;Input.parse_input_event(e);Input.flush_buffered_events()
	await ticks(3)
	if drag_off:
		var drag:=InputEventScreenDrag.new();drag.index=41;drag.position=root.get_final_transform()*(p+Vector2(-185.,40.))
		Input.parse_input_event(drag);Input.flush_buffered_events()
		p+=Vector2(-185.,40.)
	var release:=InputEventScreenTouch.new()
	release.index=41;release.position=root.get_final_transform()*p;release.pressed=false;release.canceled=cancel
	Input.parse_input_event(release);Input.flush_buffered_events()
	await ticks(3)
	return true
func joystick(finger:bool)->void:
	var e:=InputEventScreenTouch.new()
	e.index=53;e.position=root.get_final_transform()*Vector2(225.,525.);e.pressed=finger
	Input.parse_input_event(e);Input.flush_buffered_events()

func ctrl()->void:
	move_key(KEY_CTRL,true);await ticks(2);move_key(KEY_CTRL,false);await ticks(2)
func gait(goal:float,limit:int,fast:=false)->Dictionary:
	actor.yaw=PI
	var start:Vector3=actor.global_position
	var g0:Vector3=start; var peak_speed:=0.;var max_tick:=0.;var contacts:=0;var floor_count:=0;var used:=0
	var peak_head:=-INF;var minimum_head:=INF;var max_body_top:=-INF;var physical_min:=INF
	var phase:={}
	if fast:move_key(KEY_SHIFT,true)
	move_key(KEY_W,true)
	for i in limit:
		await physics_frame
		used+=1
		var p:Vector3=actor.global_position
		var d:=p-g0
		max_tick=maxf(max_tick,d.slide(Vector3.UP).length())
		peak_speed=maxf(peak_speed,float(actor.locomotion_speed))
		g0=p
		floor_count+=int(actor.is_on_floor())
		var y:float=actor.avatar.head_position_world().y-p.y
		peak_head=maxf(peak_head,y);minimum_head=minf(minimum_head,y)
		physical_min=minf(physical_min,capsule().height)
		max_body_top=maxf(max_body_top,p.y+capsule().height)
		if i%3==0:
			for f in [-1.,1.]:
				contacts+=int(actor.avatar.get_foot_contact(f).get("supported",false))
			phase[actor.avatar.active_clip]=true
		if p.z>=goal:break
	move_key(KEY_W,false)
	if fast:move_key(KEY_SHIFT,false)
	await ticks(7)
	return {"z":actor.global_position.z,"travel":actor.global_position.z-start.z,"floor":floor_count,"frames":used,
		"native_contacts":contacts,"speed":peak_speed,"max_tick":max_tick,"head_largest":peak_head,
		"head_smallest":minimum_head,"min_height":physical_min,"max_body_top":max_body_top,"clips":phase.keys()}

func low_fixture()->void:
	var origin:Vector3=point(MID_Z)
	ceiling=origin.y-.15+1.46
	beam=StaticBody3D.new();beam.name="QAOnlyLowThresholdBeam"
	var col:=CollisionShape3D.new()
	var slab:=BoxShape3D.new();slab.size=Vector3(4.2,.28,4.0);col.shape=slab
	beam.add_child(col);s.world.add_child(beam)
	beam.global_position=Vector3(X,ceiling+.14,MID_Z)
	await ticks(3)

func run()->void:
	var baseline:bool="--baseline-stock" in OS.get_cmdline_user_args()
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"));await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock title to real Solo"):await finish();return
	actor=s.visitor;hud=s.visit_controls
	await place(point(START_Z));actor.yaw=PI;await ticks(5)
	if not check(actor.is_on_floor() and bool(actor.avatar.diagnostics().authored_skin),"ordinary real terrain/FPS actor with the installed rig"):await finish();return
	var natural:=actor.global_position
	var stand_eye:float=actor.pivot.position.y
	var stand_head:float=actor.avatar.head_position_world().y-natural.y
	var standing:=capsule().height
	var same_width:=capsule().radius
	await low_fixture()
	check(absf(standing-1.74)<.003 and actor.is_on_floor(),"normal standing body and unchanged native ground")
	if baseline:
		check(not hud.action_centers().has(&"crouch_walk"),"published v7 has no crouch button")
		await ctrl()
		var leg:=await gait(MID_Z+.55,195)
		print("CROUCH_BEFORE standing=",standing," eye=",stand_eye," head=",stand_head," beam=",ceiling," native_walk=",leg)
		check(leg.z<NEAR_Z+.10 and absf(capsule().height-standing)<.001 and leg.travel>1.4,"native standing-input walk genuinely stops at the same low beam")
		print("SOLO_CROUCH_BASE ",checks-failures,"/",checks);await finish();return
	check(hud.action_centers().has(&"crouch_walk") and hud.action_centers().has(&"jump"),"single separate touch posture button and ordinary jump both available")
	check(await tap_named(&"crouch_walk",true) and absf(capsule().height-standing)<.002,"canceled touch does not alter posture")
	check(await tap_named(&"crouch_walk",false,true) and absf(capsule().height-standing)<.002,"drag off does not alter posture")
	joystick(true);await ticks(3)
	check(await tap_named(&"crouch_walk") and hud.max_touch_count>=2,"actual second touch toggles crouch while the movement finger stays captured")
	joystick(false)
	await ticks(25)
	var low_h:=capsule().height
	var low_eye:float=actor.pivot.position.y
	var low_head:float=actor.avatar.head_position_world().y-actor.global_position.y
	check(low_h>=1.26 and low_h<=1.32 and is_equal_approx(same_width,capsule().radius)
		and actor.global_position.distance_to(natural)<.025 and actor.collision_shape.position.y>low_h*.5-.005,
		"actual full-width body lowers around the same native feet")
	check(stand_eye-low_eye>.30 and stand_head-low_head>.32 and actor.is_on_floor(),"camera and authored head both lower and floor contact stays")
	var enter:=await gait(MID_Z,235,true)
	var got_under:bool=enter.z>NEAR_Z+1.70 and enter.floor>=enter.frames-3 and enter.speed>1.02 and enter.speed<1.45 and enter.max_tick<.046 and enter.native_contacts>8 and enter.min_height<=1.32
	check(got_under and capsule().height<1.32,"holding normal forward and sprint input continues real slower crouch gait under the beam; movement does not force stand")
	await ctrl();await ticks(32)
	var blocked:bool=actor._crouch.stand_blocked
	var during:=actor.global_position
	check(blocked and capsule().height<1.32 and actor.avatar.head_position_world().y<ceiling-.09,"Ctrl stand is genuinely blocked under fixed geometry without clipping up")
	var leave_:=await gait(FAR_Z,250)
	await ticks(36)
	print("CROUCH_AFTER stand=",standing," low=",low_h," old_eye=",stand_eye," low_eye=",low_eye," old_head=",stand_head," low_head=",low_head,
		" entered=",enter," under=",during," exited=",leave_," actual_height_after=",capsule().height)
	check(leave_.z>FAR_Z-.1 and absf(capsule().height-standing)<.003 and not actor.crouch_active() and actor.is_on_floor(),"normal walking gets out and pending stand completes only in clear headroom")
	var jumps:int=actor.jump_count
	await touch(&"jump");await ticks(15)
	check(actor.jump_count==jumps+1,"original jump still responds exactly once after stand")
	await ticks(66)
	beam.queue_free()
	var house:Node3D=s.world.family_layer.houses.get(121)
	if check(is_instance_valid(house),"real #121 low porch for egress regression"):
		var p0:=house.to_global(Vector3(1.35,.22,8.90))
		await place(p0);await ticks(5)
		var dir:Vector3=-house.global_basis.z
		actor.yaw=atan2(-dir.x,-dir.z)
		await ctrl();await ticks(26)
		move_key(KEY_W,true)
		for i in 165:
			await physics_frame
			if house.to_local(actor.global_position).z<6.66:break
		move_key(KEY_W,false);await ticks(6)
		var porch:=house.to_local(actor.global_position)
		print("CROUCH_PORCH local=",porch," capsule=",capsule().height)
		check(porch.z<6.66 and porch.y>.127 and capsule().height<1.32 and actor.is_on_floor(),"original real 14 cm threshold still works in crouched walking mode")
	await leave()
	game.lan.bind_address="127.0.0.1";game.lan.session_port=29379
	if check(await title_button("FriendButton") and await title_button("HostButton") and await title_button("LobbyStartButton") and await mount(),"local Host still starts through its real menu"):
		actor=s.visitor;hud=s.visit_controls
		await ctrl();await ticks(18)
		check(s.lan_role=="host" and not hud.action_centers().has(&"crouch_walk") and absf(capsule().height-standing)<.003,
			"LAN Host intentionally retains its prior posture and unchanged collision")
	print("SOLO_CROUCH_NATIVE ",checks-failures,"/",checks)
	await finish()
