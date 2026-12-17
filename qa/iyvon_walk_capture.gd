extends SceneTree
const Scene=preload("res://game/main.tscn")
var game:Node3D
func _initialize()->void:run.call_deferred()
func key(down:bool)->void:
	var ev:=InputEventKey.new()
	ev.physical_keycode=KEY_W
	ev.pressed=down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
func run()->void:
	root.size=Vector2i(800,450)
	game=Scene.instantiate()
	game.inspection=true
	root.add_child(game)
	var house:Node3D=game.settlement.buildings[0]
	var door:Node3D=game.settlement.doors[0]
	var at:Vector3=door.to_global(Vector3(0,.04,-2.04))
	var inside:Vector3=door.to_global(Vector3(0,.04,2.15))
	game.player.global_position=at
	game.player.reset_motion()
	var direction:Vector3=inside-at
	game.player.yaw=atan2(-direction.x,-direction.z)
	game.player.pitch=0.0
	game._update_rural_observers()
	for i in 24:await process_frame
	door.request_passage()
	key(true)
	for i in 26:await process_frame
	key(false)
	var local:Vector3=door.to_local(game.player.global_position)
	var passed:bool=door.slides>0 and local.z>0.22 and local.z<4.4
	print("OROM_IYVON_WALK ",JSON.stringify({"passed":passed,"start":str(at),"end":str(game.player.global_position),"door_local_z":local.z,"door_slides":door.slides}))
	for i in 10:await process_frame
	game.queue_free()
	for i in 4:await process_frame
	quit(0 if passed else 1)
