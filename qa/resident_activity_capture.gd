extends SceneTree
## Arranged visual QA in the actual playable world, with shipped resident meshes,
## real held props and runtime IK. This is not evidence of autonomous decisions.
const Scene = preload("res://game/main.tscn")
const Activity = preload("res://game/resident_activity.gd")
var game: Node3D
var actor: CharacterBody3D
var props: Node3D
var camera: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func settle(count: int) -> void:
	for i in count:
		props.tick(1.0/60.0)
		actor.avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,actor.facing,false)
		await process_frame
	await RenderingServer.frame_post_draw

func capture(title: String, at: Vector3, target: Vector3, fov: float) -> void:
	camera.global_position = at
	camera.fov = fov
	camera.look_at(target,Vector3.UP)
	await settle(12)
	root.get_texture().get_image().save_png("res://build/resident-"+title+".png")
	print("RESIDENT_CAPTURE ",title," ",JSON.stringify(props.diagnostics()))

func _run() -> void:
	if DisplayServer.get_name()=="headless": push_error("Capture needs actual rendering");quit(2);return
	game = Scene.instantiate()
	game.inspection = true
	root.add_child(game)
	game.set_process(false)
	game.life.save_enabled = false
	game.life.set_process(false)
	game.controls.hud_visible = false
	game.player.enabled = false
	game.player.visible = false
	for resident in game.life.humans: resident.set_physics_process(false)
	actor = game.life.humans[1]
	actor.facing = 0.0
	actor.velocity = Vector3.ZERO
	actor.route.clear()
	actor.seated = false
	actor.swimming = false
	actor.global_position = Vector3(-13,0,game.Shore.waterline(-13)+0.8)
	actor.global_position.y = game._shore_height(actor.position.x,actor.position.z)+0.025
	game.player.global_position = actor.global_position+Vector3(4,0,4)
	props = actor.get_node_or_null("ResidentActivity")
	if props == null:
		props = Activity.new()
		actor.add_child(props)
	props.automatic = false
	props.setup(actor,game.player)
	camera = Camera3D.new()
	camera.near = 0.035
	camera.far = 240.0
	game.add_child(camera)
	camera.make_current()
	game.climate.elapsed_seconds = (8.5-game.Climate.START_HOUR)*60.0
	game.clock_seconds = 8.5*60.0
	game._update_climate(0.0)
	actor.state = "phone"
	await settle(70)
	await capture("phone",actor.global_position+Vector3(1.1,1.63,-1.6),actor.global_position+Vector3(0.04,1.28,-0.16),44.0)
	await capture("phone-back",actor.global_position+Vector3(0.51,1.60,0.18),actor.global_position+Vector3(0.16,1.34,-0.33),43.0)
	actor.state = "fish"
	await settle(70)
	await capture("fishing",actor.global_position+Vector3(3.4,2.0,2.7),actor.global_position+Vector3(-0.10,1.0,-1.2),52.0)
	await capture("fishing-grip",actor.global_position+Vector3(0.95,1.50,-1.38),actor.global_position+Vector3(0.06,1.15,-0.20),47.0)
	print("OROM_RESIDENT_VISUAL_OK actual scene, arranged activity states, ",RenderingServer.get_current_rendering_method())
	game.queue_free()
	await process_frame
	quit()
