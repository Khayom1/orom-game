extends SceneTree
## Run twice with the same dedicated XDG_DATA_HOME: --write-world, then
## --continue-world; optional --new-world verifies the older file archive.
const Checkpoint:=preload("res://game/yozgand/district_solo_checkpoint.gd")
const Spawn:=preload("res://game/yozgand/district_spawn.gd")
var failures:=0
var checks:=0

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1
	print("SOLO_WORLD ","PASS " if ok else "FAIL ",label)

func _initialize()->void:
	run.call_deferred()

func wait_ready(game:Node)->bool:
	var deadline:=Time.get_ticks_msec()+240000
	while game._loading and Time.get_ticks_msec()<deadline:await process_frame
	return not game._loading and game.mount_stage=="ready" and is_instance_valid(game.session) and not game.menu.visible

var _ending:=false
func end()->void:
	if _ending:return
	_ending=true
	_finish_after_scene_release.call_deferred()

func _finish_after_scene_release()->void:
	# Let the derived run() coroutine return before releasing the real world;
	# keep the deliberately saved checkpoint byte-exact during teardown.
	var prior:=FileAccess.get_file_as_bytes(Checkpoint.PATH)
	if is_instance_valid(current_scene):
		var scene:=current_scene
		current_scene=null
		scene.queue_free()
		await process_frame
		if is_instance_valid(scene):
			push_error("Continuation fixture scene did not release")
			failures+=1
	# Drain queued deletions and background resource references normally, not by
	# filtering the strict native ERROR gate or altering the saved test state.
	for i in 12:await process_frame
	if FileAccess.get_file_as_bytes(Checkpoint.PATH)!=prior:
		push_error("Continuation fixture teardown changed saved checkpoint")
		failures+=1
	print("SOLO_WORLD RESULT ",checks-failures,"/",checks)
	quit(failures)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if "--write-world" not in args and "--continue-world" not in args and "--new-world" not in args:quit(1);return
	if DisplayServer.get_name()!="headless":root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 8:await physics_frame
	var game:=current_scene
	if "--write-world" in args:
		# Never use a live player's user://. This fixture intentionally writes.
		if Checkpoint.valid_save():quit(1);return
		game.menu.solo_start=&"panj"
		game._solo()
		check(await wait_ready(game),"real district comes up before initial save")
		if not is_instance_valid(game.session):end();return
		var s:CanvasLayer=game.session
		var actor:CharacterBody3D=s.visitor
		var before:=actor.global_position
		var sampler:=Spawn.new()
		sampler.setup(s.world,[actor.get_rid()])
		var foot:=sampler.outdoor(before,before)
		check(foot.is_finite() and foot.distance_to(before)>1.7,"pick independently safe non-spawn checkpoint")
		if not foot.is_finite():end();return
		actor.global_position=foot
		actor.reset_motion()
		actor.yaw=-1.17
		actor.pitch=.19
		for i in 8:await physics_frame
		game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		var state:=Checkpoint.read_save()
		check(not state.is_empty() and state.district=="panj","real app-pause writes valid Save")
		if not state.is_empty():
			check(Checkpoint.vector(state.foot).distance_to(actor.global_position)<.01 and absf(state.yaw+1.17)<.01,"position and yaw stored outside spawn")
		end();return
	var old:=Checkpoint.read_save()
	check(not old.is_empty(),"real prior process snapshot is visible")
	if old.is_empty():end();return
	if "--new-world" in args:
		var old_raw:=FileAccess.get_file_as_bytes(Checkpoint.PATH)
		game.menu.solo_start=&"yozgand"
		game._solo()
		check(await wait_ready(game),"new selected Yozgand mounts")
		var saved:=Checkpoint.read_save()
		check(not saved.is_empty() and saved.district=="yozgand","new world is active, not previous Panj")
		var archived:=false
		for name:String in DirAccess.get_files_at("user://solo-archives"):
			if FileAccess.get_file_as_bytes("user://solo-archives/".path_join(name))==old_raw:archived=true
		check(archived,"exact prior checkpoint still exists separately")
		end();return
	if game.menu.has_method("set_continue_available"):
		var continue_button:=game.menu.find_child("ContinueButton",true,false) as Button
		check(is_instance_valid(continue_button) and not continue_button.disabled,"real menu exposes Continue when checkpoint valid")
	game._continue_solo()
	check(await wait_ready(game),"Continue opens streamed district and unlocks real input")
	if not is_instance_valid(game.session):end();return
	var actor:CharacterBody3D=game.session.visitor
	check(game.menu.solo_start==StringName(old.district),"saved district not overwritten by title's default")
	check(actor.global_position.distance_to(Checkpoint.vector(old.foot))<.13 and absf(actor.yaw-old.yaw)<.025,"real player resumes precise non-spawn location and yaw")
	check(int(game.last_spawn_preparation.get("grounded_physics_observations",0))>=3,"real geometry collision check still gates restored view")
	end()
