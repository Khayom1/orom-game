extends SceneTree
const World=preload("res://game/rural_world.gd")
const Climate=preload("res://game/climate.gd")

func _initialize() -> void:
	run.call_deferred()

func pose(x: Transform3D) -> Array:
	return [str(x.origin),str(x.basis.x),str(x.basis.y),str(x.basis.z)]

func run() -> void:
	var stage:=Node3D.new()
	root.add_child(stage)
	var world:=World.new()
	stage.add_child(world)
	var player:=CharacterBody3D.new()
	player.position=Vector3(251,92,1506)
	stage.add_child(player)
	world.setup(player,Climate.new(),null)
	var until:=Time.get_ticks_msec()+35000
	while not world.sites.has("chashmasor") and Time.get_ticks_msec()<until:
		await process_frame
	if not world.sites.has("chashmasor"):
		quit(2)
		return
	var site:Node3D=world.sites.chashmasor
	var house:=site.get_node("cha_home_01") as Node3D
	var shapes:Array=[]
	for shape:CollisionShape3D in house.find_children("*","CollisionShape3D",true,false):
		var data:Shape3D=shape.shape
		var size:String="unknown"
		if data is BoxShape3D:
			size=str(data.size)
		elif data is CapsuleShape3D or data is CylinderShape3D:
			size=str(Vector2(data.radius,data.height))
		elif data is SphereShape3D:
			size=str(data.radius)
		if size=="unknown":
			push_error("Unrecorded shape "+data.get_class())
			quit(3)
			return
		shapes.append([house.get_path_to(shape),data.get_class(),size,pose(shape.global_transform),shape.disabled])
	var doors:Array=[]
	for i in site.doors.size():
		var door:Node3D=site.doors[i]
		doors.append([i,site.get_path_to(door),pose(door.global_transform)])
	var file:=FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
	if file==null:quit(4);return
	file.store_string(JSON.stringify({"house":pose(house.global_transform),"shapes":shapes,"doors":doors},"  "))
	file.close()
	print("OROM_C01_COLLISION_TRANSFORMS ",shapes.size(),"/",doors.size())
	stage.queue_free()
	await process_frame
	quit(0)
