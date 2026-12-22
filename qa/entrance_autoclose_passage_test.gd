extends SceneTree
## Production sliding leaf, including rotated settlement doors. Character capsule
## uses Godot's native move_and_slide on a test floor; not a whole-map trial.
const CabinDoor := preload("res://game/sliding_door.gd")
const SettlementDoor := preload("res://game/settlement_door.gd")
var checks := 0
var failures := 0

class Walker extends CharacterBody3D:
	var motion := Vector3.ZERO
	func _physics_process(delta: float) -> void:
		velocity.x = motion.x
		velocity.z = motion.z
		velocity.y -= 12.0 * delta
		move_and_slide()

func _initialize() -> void: run.call_deferred()

func expect(value: bool, label: String) -> void:
	checks += 1
	if not value: failures += 1
	print(("PASS " if value else "FAIL ") + label)

func ticks(count: int) -> void:
	for _i in count: await physics_frame

func run() -> void:
	var floor := StaticBody3D.new()
	var square := BoxShape3D.new()
	square.size=Vector3(100,.4,100)
	var support := CollisionShape3D.new()
	support.shape=square
	support.position.y=-.2
	floor.add_child(support)
	root.add_child(floor)
	for variant in 2:
		var door: Node3D = CabinDoor.new() if variant == 0 else SettlementDoor.new()
		door.position.x=16.0*variant
		door.rotation.y=0.0 if variant==0 else deg_to_rad(71.0)
		root.add_child(door)
		door.setup(1.7,1.0 if variant==0 else -1.0,Color.BROWN)
		for side: float in [-1.,1.]:
			var label := "door %s approach %s: " % [variant,side]
			var walker := Walker.new()
			walker.collision_layer=2
			walker.collision_mask=1|4|16
			var capsule := CapsuleShape3D.new()
			capsule.radius=.29
			capsule.height=1.74
			var hull := CollisionShape3D.new()
			hull.shape=capsule
			hull.position.y=.87
			walker.add_child(hull)
			walker.position=door.to_global(Vector3(0,.06,side*1.36))
			root.add_child(walker)
			await ticks(7)
			expect(walker.is_on_floor() and not door.is_open,label+"start grounded outside closed leaf")
			door.request_passage()
			await ticks(42)
			var heading := door.global_basis * Vector3(0,0,-side)
			walker.motion=heading*1.8
			for _i in 90:
				await physics_frame
				if side*door.to_local(walker.global_position).z<=.045:break
			walker.motion=Vector3.ZERO
			expect(absf(door.to_local(walker.global_position).z)<.11,label+"reached threshold through opening")
			await ticks(150)
			expect(door.is_open and door.fraction>=.999 and walker.is_on_floor(),label+"auto-close waited for occupied threshold")
			walker.motion=heading*1.8
			for _i in 90:
				await physics_frame
				if side*door.to_local(walker.global_position).z<=-1.20:break
			walker.motion=Vector3.ZERO
			expect(side*door.to_local(walker.global_position).z<=-1.20 and walker.is_on_floor(),label+"walked out without being trapped")
			await ticks(85)
			expect(not door.is_open and door.fraction<=.001,label+"closed after exit")
			walker.queue_free()
			await ticks(2)
		door.queue_free()
		await ticks(2)
	print("OROM_PASSAGE ",checks-failures,"/",checks)
	quit(int(failures>0))
