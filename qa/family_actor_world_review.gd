extends "res://qa/hospital_game_proof.gd"
## Temporary F01 preview inside actual OROM. This is not a gameplay NPC swap.
## Prospective asset fixtures remain in qa/, outside user-facing exports.
## godot --path . --audio-driver Dummy --fixed-fps 60 --script
##   res://qa/family_actor_world_review.gd -- /fresh/path
## Headless checks imported bone motion/physical support; native gives raw
## original game framebuffer with a clearly labeled inspection camera.
const PAIR := ["res://qa/fixtures/family_review/before.glb","res://qa/fixtures/family_review/after.glb"]
const SPOT := Vector3(276.55,92.001,1531.7)

var pose_pairs := {}
var source_hashes := {}
var review_eye_y := 1.58

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var height := OS.get_environment("FAMILY_REVIEW_FACE_Y")
	if height.is_valid_float():
		review_eye_y=clampf(float(height),.65,2.15)
	if args.size() != 1:
		printerr("Provide a fresh output directory.")
		quit(2)
		return
	out = ProjectSettings.globalize_path(args[0])
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		quit(2)
		return
	native = DisplayServer.get_name() != "headless"
	var low := OS.has_environment("FAMILY_REVIEW_LOW")
	root.size = Vector2i(800,450) if low else Vector2i(1280,720)
	RenderingServer.viewport_set_update_mode(root.get_viewport_rid(), RenderingServer.VIEWPORT_UPDATE_DISABLED)
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	check("actual OROM Main initialized",game.initialized)
	game.settings.adaptive=false
	game.settings.quality=0 if low else 1
	game._apply_settings()
	game.player.enabled=false
	game.player.set_physics_process(false)
	game.player.global_position=ORIGIN+Vector3.UP*.045
	game.player.reset_motion()
	game._update_rural_observers()
	var limit := Time.get_ticks_msec()+150000
	while Time.get_ticks_msec()<limit and not _ready_spot():
		await process_frame
	check("Chashmasor assets and ground available",_ready_spot())
	if not _ready_spot():
		_complete()
		return
	site=game.rural_world.hospital
	await frames(4)
	clock(HOUR)
	hud(false)
	var cam:=Camera3D.new()
	game.add_child(cam)
	cam.name="F01ReviewCamera"
	cam.near=.055
	cam.far=50.0 if low else game.camera.far
	var end_position := SPOT + Vector3(3.2,0,0)
	# Three world-space ground probes and one full proxy capsule sweep.
	var space:=game.get_world_3d().direct_space_state
	for point:Vector3 in [SPOT,SPOT.lerp(end_position,.5),end_position]:
		var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*.6,point-Vector3.UP*.45,1))
		check("candidate walking ground "+str(point.x),hit.has("position") and absf(hit.position.y-point.y)<.025,hit.get("position"))
	var sweep := PhysicsShapeQueryParameters3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height=1.70
	capsule.radius=.26
	sweep.shape=capsule
	sweep.collision_mask=1
	sweep.transform=Transform3D(Basis.IDENTITY, SPOT+Vector3.UP*.88)
	sweep.motion=end_position-SPOT
	var fraction:=space.cast_motion(sweep)
	check("clear three-metre town walk",fraction.size()==2 and fraction[0]>.998,fraction)
	for i in PAIR.size():
		var tag: String = "before" if i==0 else "after"
		var path: String = PAIR[i]
		var model_file := load(path) as PackedScene
		check("native imported actor "+tag,model_file!=null)
		if model_file==null:
			continue
		source_hashes[tag]=FileAccess.get_sha256(path)
		var model:=model_file.instantiate() as Node3D
		game.add_child(model)
		model.global_position=SPOT
		var rig:=model.find_children("*","Skeleton3D",true,false).front() as Skeleton3D
		var ap:=model.find_children("*","AnimationPlayer",true,false).front() as AnimationPlayer
		check("24-bone native rig and original clips "+tag,
			is_instance_valid(rig) and rig.get_bone_count()==24 and is_instance_valid(ap) and ap.has_animation("idle") and ap.has_animation("walk"))
		if not is_instance_valid(rig) or not is_instance_valid(ap):
			model.queue_free()
			continue
		ap.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		ap.play("idle")
		ap.seek(.22,true)
		ap.advance(0)
		rig.force_update_all_bone_transforms()
		await _actor_view(cam,tag+"-face",SPOT+Vector3(.12,review_eye_y+.07,1.18),SPOT+Vector3(0,review_eye_y,0),26.0)
		await _actor_view(cam,tag+"-quarter",SPOT+Vector3(.82,review_eye_y+.16,1.25),SPOT+Vector3(0,review_eye_y-.04,0),27.0)
		await _actor_view(cam,tag+"-profile",SPOT+Vector3(1.22,review_eye_y+.07,.12),SPOT+Vector3(0,review_eye_y+.01,0),27.0)
		await _actor_view(cam,tag+"-left",SPOT+Vector3(-1.22,review_eye_y+.07,.12),SPOT+Vector3(0,review_eye_y+.01,0),27.0)
		# The authored walk is posed through a constant-rate surveyed path.
		# This evaluates the two rigs' positions, not legacy AI behavior.
		model.rotation.y=PI/2.0
		ap.play("walk")
		var points: Array=[]
		for j in 20:
			var phase := j/20.0
			ap.seek(phase*ap.get_animation("walk").length,true)
			ap.advance(0)
			rig.force_update_all_bone_transforms()
			model.global_position=SPOT.lerp(end_position,phase)
			var feet: Array = []
			for side in ["L","R"]:
				var joint:=rig.find_bone("Bip01 "+side+" Foot")
				if joint>=0:
					feet.append(rig.get_bone_global_pose(joint).origin)
			points.append(feet)
			if j in [5,14]:
				var c:=model.global_position
				await _actor_view(cam,tag+"-walk-"+str(j),c+Vector3(2,1.13,.84),c+Vector3(0,.84,0),46.0)
		pose_pairs[tag]=points
		model.queue_free()
		await process_frame
	check("20 walking phases retain paired native left & right foot poses",
		pose_pairs.has("before") and pose_pairs.has("after") and pose_pairs.before.size()==20 and pose_pairs.before[0].size()==2 and pose_pairs.before==pose_pairs.after)
	_complete()

func _ready_spot() -> bool:
	return game.world_stream.is_area_ready(ORIGIN,46.0) and game.world_stream.diagnostics().backdrop_ready and is_instance_valid(game.rural_world.hospital)

func _actor_view(cam:Camera3D,label:String,eye:Vector3,target:Vector3,fov:float) -> void:
	if not native:
		return
	var select: String = OS.get_environment("FAMILY_REVIEW_SHOTS")
	if not select.is_empty() and not select.split(",").has(label):
		return
	cam.fov=fov
	cam.global_position=eye
	cam.look_at(target)
	cam.make_current()
	await shot(label,"F01 test actor and inspection camera in actual OROM town; no stock NPC replacement.")

func _complete() -> void:
	var failures:=0
	for row in checks:
		if not row.passed: failures+=1
	var p:=FileAccess.open(out.path_join("stock-family-review.json"),FileAccess.WRITE)
	if p:
		p.store_string(JSON.stringify({"scope":"temporary actor in stock OROM rendering, not NPC integration",
			"native":native,"stock_preset":game.settings.quality,"resolution":root.size,"framing_eye_y_m":review_eye_y,"renderer":RenderingServer.get_current_rendering_method(),"device":RenderingServer.get_video_adapter_name(),
			"inputs":source_hashes,"checks":checks,"views":views,"passed":failures==0},"  "))
		p.close()
	print("OROM_FAMILY_CONTEXT ",checks.size()-failures,"/",checks.size())
	game.queue_free()
	await process_frame
	quit(0 if failures==0 else 4)
