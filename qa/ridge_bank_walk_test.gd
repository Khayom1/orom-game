extends SceneTree
## Use --layout=res://build/old_layout.gd for a matched terrain-only replay.
## WorldStream/Player/TouchControls and the engine are held fixed. No props,
## artificial movement, jumps, floor override or teleport after placement.
const Stream=preload("res://game/world_stream.gd")
const Player=preload("res://game/player.gd")
const Controls=preload("res://game/touch_controls.gd")

func _initialize()->void:_run.call_deferred()

func forward(pressed:bool)->void:
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_W
	event.pressed=pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _run()->void:
	var path:="res://game/rural_layout.gd"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--layout="):path=arg.trim_prefix("--layout=")
	var layout:=load(path) as Script
	var terrain:=Callable(layout,"height")
	if layout==null or not terrain.is_valid():
		push_error("Missing layout: "+path)
		quit(2)
		return
	var stream:=Stream.new()
	root.add_child(stream)
	stream.configure(null,terrain)
	var pad:=Controls.new()
	root.add_child(pad)
	var player:=Player.new()
	player.controls=pad
	player.terrain_height=terrain
	player.water_bed_height=terrain
	player.water_height=Callable(layout,"water_height")
	player.terrain_ready=stream.is_ground_ready
	root.add_child(player)
	player.position=Vector3(92,terrain.call(92,1946)+.12,1946)
	player.yaw=-PI*.5
	player.set_physics_process(false)
	stream.set_observers([player.position])
	var deadline:=Time.get_ticks_msec()+20000
	while not stream.is_area_ready(player.position,28) and Time.get_ticks_msec()<deadline:
		await process_frame
	var ready:=stream.is_area_ready(player.position,28)
	player.set_physics_process(ready)
	for _frame in 20:await physics_frame
	var start:=player.position
	var previous:=start
	var largest_step:=0.0
	var support_gap:=0.0
	var supported:=0
	var ticks:=0
	var wet:=false
	var progressed:=start.x
	var stalled:=0
	if ready and player.is_on_floor():
		forward(true)
		for _frame in 1100:
			await physics_frame
			var at:=player.position
			ticks+=1
			largest_step=maxf(largest_step,at.distance_to(previous))
			previous=at
			stream.set_observers([at])
			wet=wet or player.in_water
			var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.3,at-Vector3.UP*.5,1)
			var hit:=player.get_world_3d().direct_space_state.intersect_ray(ray)
			if player.is_on_floor() and stream.is_ground_ready(at) and not hit.is_empty():
				supported+=1
				support_gap=maxf(support_gap,absf(at.y-hit.position.y))
			if at.x>=118:break
			stalled+=1
			if at.x>progressed+.02:
				progressed=at.x
				stalled=0
			if stalled>90:break
		forward(false)
	var passed:=ready and player.position.x>=118 and absf(player.position.z-1946)<.5 \
		and ticks>0 and supported==ticks and not wet and player.jump_count==0 \
		and largest_step<.10 and support_gap<.10 and is_equal_approx(player.floor_max_angle,deg_to_rad(48))
	print("OROM_RIDGE_WALK ",JSON.stringify({"passed":passed,"ready":ready,"start":start,
		"end":player.position,"supported":supported,"ticks":ticks,"max_step_m":largest_step,
		"max_support_gap_m":support_gap,"layout_sha256":FileAccess.get_sha256(path),
		"engine":Engine.get_version_info().string,"jumps":player.jump_count,"wet":wet}))
	player.set_physics_process(false)
	stream.shutdown()
	stream.queue_free()
	player.queue_free()
	pad.queue_free()
	for _frame in 3:await process_frame
	quit(0 if passed else 1)
