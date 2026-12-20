extends "res://qa/yozgand_solo_shallows_test.gd"
## Native stock menu, normal key/touch actions, the existing authored basin.
## Only a single dry starting point is staged before the continuous trip.
const DIVE := &"swim_depth"
var basin:Node3D

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"touch normal title and mount Solo district"):await finish();return
	actor=s.visitor;drain=s.world.get_node("DocumentedWaterPoints")
	basin=drain.get("solo_basin")
	if not check(is_instance_valid(basin) and bool(actor.avatar.diagnostics().authored_skin),"existing finite basin and real skinned swimmer"):await finish();return
	await place(floor_at(basin._world(-22.,0.)),basin.along)
	check(actor.is_on_floor() and not actor.in_water and c.action_centers().has(&"jump") and not c.action_centers().has(DIVE),"dry land has only ordinary jump")
	var wade_frames:=0
	walk(true)
	for i in 1300:
		await physics_frame
		if actor.in_water and not actor.swimming:
			wade_frames+=1
			if c.action_centers().has(DIVE):wade_frames=-10000
		var p:Vector2=local_at()
		if p.x>-.85:break
	walk(false);await ticks(36)
	if not check(wade_frames>20 and actor.swimming and not actor.is_on_floor() and actor.swim_motion.depth>1.7,"ordinary approach passes grounded wade into native surface swim, no wade dive"):await finish();return
	check(c.action_centers().has(DIVE) and not c.action_centers().has(&"jump") and not c.action_centers().has(&"phone"),"in deep Solo context the old jump slot becomes the only depth control")
	# A cancelled tap cannot enter the dive state.
	var tap_at:=at(DIVE)
	screen(tap_at,true);screen(tap_at,false,2,true)
	await ticks(7)
	check(not actor.swim_motion.diving,"cancelled touch leaves the character on the surface")
	var pre_y:float=actor.global_position.y;var pre_head:=head_depth()
	var jumps:int=actor.jump_count
	if not check(touch(DIVE),"actual root touchscreen fires contextual dive"):await finish();return
	await ticks(68)
	var active_depth:=head_depth()
	var down_m:float=pre_y-actor.global_position.y
	var safe_y:float=bed_clearance()
	if not check(actor.swimming and actor.swim_motion.diving and actor.swim_motion.dive_head_under and active_depth>.15 and down_m>.18 and safe_y>.04 and actor.jump_count==jumps,"native capsule descends, real eyes submerge, toes clear bed, no jump"):await finish();return
	var start:Vector2=local_at()
	var swim_move:=await steer_below()
	var finish_xy:Vector2=local_at()
	check(swim_move.under_ticks>=55 and finish_xy.x-start.x>0.60 and start.y-finish_xy.y>0.43 and swim_move.min_clearance>=.04 and swim_move.max_tick_m<.085,"at real submerged depth steering changes in-plane direction without steps or teleport")
	check(actor.swim_motion.dive_air<actor.swim_motion.DIVE_AIR_SECONDS-1. and not c.action_centers().has(&"jump"),"air spent only while actual eyes are submerged, one control still present")
	touch(DIVE)
	await ticks(95)
	check(not actor.swim_motion.diving and actor.swimming and not actor.swim_motion.dive_head_under and head_depth()<-.03,"same touch manually restores ordinary surface swimming")
	key(KEY_SPACE,true);await ticks(1);key(KEY_SPACE,false);await ticks(62)
	check(actor.swim_motion.diving and head_depth()>.13,"Space triggers the same physical dive from the old jump key")
	var auto_samples:=0;var lowest:=1.
	for i in 620:
		await physics_frame
		auto_samples+=1
		lowest=minf(lowest,float(actor.swim_motion.dive_air))
		if not actor.swim_motion.diving and not actor.swim_motion.dive_head_under:break
	check(auto_samples<610 and lowest<.01 and not actor.swim_motion.diving and actor.swimming and head_depth()<.05,"air exhaustion automatically brings the same character to the surface, no health/damage rule")
	await ticks(145)
	var air_back:float=actor.swim_motion.dive_air
	check(air_back>=2. and c.action_centers().has(DIVE),"breath returns at real surface and option returns")
	touch(DIVE);await ticks(65)
	check(actor.swim_motion.diving and head_depth()>.12,"repeat dive works after air recovery")
	var start_exit:Vector2=local_at()
	walk(true)
	for i in 1350:
		await physics_frame
		if local_at().x>22.:break
	walk(false);await ticks(22)
	check(local_at().x-start_exit.x>19. and not actor.swim_motion.diving and not actor.in_water and actor.is_on_floor() and not c.action_centers().has(DIVE) and c.action_centers().has(&"jump"),"same original slope returns to walking and hides the dive action on dry ground")
	print("SOLO_DIVE_METRICS before_eye_depth_m=",pre_head," feet_descend_m=",down_m," actual_eye_depth_m=",active_depth," bed_clearance_m=",safe_y," steering=",swim_move," air_return_ticks=",auto_samples," exit_station=",local_at().x)
	print("SOLO_DIVE_NATIVE ",checks-failures,"/",checks)
	await finish()

func local_at()->Vector2:
	return basin._station(Vector2(actor.global_position.x,actor.global_position.z))

func head_depth()->float:
	var head:Vector3=actor.avatar.head_position_world()+Vector3.UP*.065
	return actor.water_surface_at(head.x,head.z)-head.y

func bed_clearance()->float:
	var q:=actor.global_position
	return q.y-actor.water_bed_height.call(q.x,q.z)

func key(code:Key,down:bool)->void:
	var e:=InputEventKey.new()
	e.physical_keycode=code;e.keycode=code;e.pressed=down
	Input.parse_input_event(e);Input.flush_buffered_events()

func steer_below()->Dictionary:
	var last:=actor.global_position
	var min_clear:=100.
	var max_tick:=0.
	var under:=0
	for button:Key in [KEY_S,KEY_D]:
		key(button,true)
		for i in 42:
			await physics_frame
			var q:=actor.global_position
			max_tick=maxf(max_tick,q.distance_to(last));last=q
			min_clear=minf(min_clear,bed_clearance())
			if actor.swim_motion.diving and actor.swim_motion.dive_head_under:under+=1
		key(button,false)
	await ticks(6)
	return {"under_ticks":under,"min_clearance":min_clear,"max_tick_m":max_tick}
