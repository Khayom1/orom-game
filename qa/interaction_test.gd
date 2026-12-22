extends SceneTree
const Player=preload("res://game/player.gd")
const Controls=preload("res://game/touch_controls.gd")
const Interaction=preload("res://game/interaction.gd")
const Stone=preload("res://game/stone.gd")
# Context fixtures expose only the state queried by the production interaction
# system; physical pickup and release still use the real player and stone.
class ContextActor:
	extends Node3D
	var has_seat:=false
	var seat_position:=Vector3.ZERO
	var state:StringName=&"idle"

var checks:Array[Dictionary]=[]
var world:Node3D
var player:CharacterBody3D
var controls:Control
var interaction:Node
var splashes:=0

func _initialize() -> void: _run.call_deferred()
func frames(count:int) -> void:
	for i in count: await physics_frame
func check(label:String,passed:bool,details:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":details})
	print(("PASS " if passed else "FAIL ")+label+" "+str(details))
func box(at:Vector3,size:Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.position=at
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	collision.shape=shape
	body.add_child(collision)
	world.add_child(body)
	return body
func stone(at:Vector3) -> RigidBody3D:
	var item:=Stone.new()
	item.position=at
	item.terrain_height=func(_x:float,z:float)->float:return -3.0 if z < -2.0 else 0.0
	item.touched_water.connect(func(_at:Vector2,_power:float):splashes+=1)
	world.add_child(item)
	return item

func _run() -> void:
	Engine.max_fps=60
	root.size=Vector2i(1280,720)
	world=Node3D.new()
	root.add_child(world)
	box(Vector3(0,-0.5,3),Vector3(20,1,10))
	box(Vector3(0,-3.5,-8),Vector3(20,1,12))
	controls=Controls.new()
	root.add_child(controls)
	player=Player.new()
	player.controls=controls
	player.position=Vector3(0,0.05,0)
	player.first_person=true
	player.pitch=-0.85
	world.add_child(player)
	interaction=Interaction.new()
	world.add_child(interaction)
	interaction.setup(player,controls)
	var item:=stone(Vector3(0,0.10,-0.75))
	await frames(70)
	interaction.refresh_context()
	check("reachable aimed stone offers pickup",interaction.target==item and interaction.action==&"pickup")
	check("gaze never auto picks up",not item.held and interaction.held==null)
	item.freeze=true
	item.position=Vector3(0,0.1,-4)
	await frames(2)
	interaction.refresh_context()
	check("distant object hides pickup",interaction.action!=&"pickup")
	item.position=Vector3(0,0.1,-0.75)
	var wall:=box(Vector3(0,1.0,-0.65),Vector3(1.8,2.0,0.15))
	await frames(4)
	interaction.refresh_context()
	check("solid obstruction blocks context",interaction.action!=&"pickup")
	wall.queue_free()
	await frames(4)
	interaction.refresh_context()
	var interrupted:bool=interaction.execute(&"pickup")
	await frames(8)
	wall=box(Vector3(0,0.8,-0.55),Vector3(1.6,1.6,0.18))
	await frames(60)
	check("obstruction before hand contact cancels pickup",interrupted and interaction.held==null and not item.held and not interaction.busy)
	wall.queue_free()
	await frames(4)
	interaction.refresh_context()
	var confirmed:bool=interaction.execute(&"pickup")
	await frames(35)
	check("confirmed pickup attaches same rigid body",confirmed and interaction.held==item and item.held and item.freeze)
	check("hand contact stays busy until animation finishes",interaction.busy and not interaction.execute(&"throw"))
	await frames(25)
	check("holding offers throw and place",interaction.action==&"throw" and controls.secondary_visible)
	check("human action cannot replace held object",not interaction.execute(&"talk"))
	interaction.execute(&"secondary")
	await frames(75)
	check("place restores gravity and collision",interaction.held==null and not item.held and not item.freeze and item.position.y<0.15,item.position)
	check("handling does not duplicate stones",get_nodes_in_group("orom_stone").size()==1)
	# Put an obstacle between the torso and the held stone. Observe its position
	# synchronously at the release signal, before subsequent rigid-body motion.
	item.freeze=true
	item.linear_velocity=Vector3.ZERO
	item.position=Vector3(0,0.1,-0.75)
	await frames(6)
	interaction.execute(&"pickup")
	await frames(65)
	wall=box(Vector3(0.1,1.0,-0.22),Vector3(1.4,1.8,0.06))
	await frames(4)
	var released_at:Array[Vector3]=[]
	interaction.performed.connect(func(kind:StringName,object:Node3D):
		if kind==&"place": released_at.append(object.global_position))
	var desired:Vector3=interaction.hand_transform().origin
	var placed:bool=interaction.execute(&"secondary")
	await frames(65)
	var release_z:float=released_at[0].z if not released_at.is_empty() else -99.0
	check("release sphere sweep keeps stone on near side of wall",placed and released_at.size()==1 and desired.z<wall.position.z-0.03 and release_z>wall.position.z+0.08,{"desired_z":desired.z,"released_z":release_z})
	wall.queue_free()
	item.freeze=true
	item.linear_velocity=Vector3.ZERO
	item.position=Vector3(7,0.1,2)
	player.position=Vector3(0,0.05,0)
	player.velocity=Vector3.ZERO
	player.pitch=-0.7
	var seat:=Node3D.new()
	seat.position=Vector3(0,0,-1.2)
	world.add_child(seat)
	seat.add_to_group("orom_seat")
	await frames(20)
	interaction.refresh_context()
	check("unoccupied seat offers sitting",interaction.target==seat and interaction.action==&"sit")
	var human:=ContextActor.new()
	human.position=seat.position+Vector3(0,0,0.35)
	world.add_child(human)
	human.add_to_group("orom_human")
	await frames(2)
	interaction.refresh_context()
	check("occupied seat cannot be selected or entered",interaction.action!=&"sit" and not interaction.execute(&"sit"))
	human.position=Vector3(5,0,2)
	human.has_seat=true
	human.seat_position=seat.position
	interaction.refresh_context()
	check("NPC seat reservation blocks player sitting",interaction.action!=&"sit" and not interaction.execute(&"sit"))
	human.has_seat=false
	interaction.refresh_context()
	check("released reservation restores seat context",interaction.target==seat and interaction.action==&"sit")
	seat.queue_free()
	human.position=Vector3(0,0,-1.7)
	player.pitch=-0.1
	await frames(20)
	interaction.refresh_context()
	check("nearby human offers conversation rather than pickup",interaction.target==human and interaction.action==&"talk" and not interaction.execute(&"pickup"))
	human.state=&"flee"
	interaction.refresh_context()
	check("fleeing human does not offer conversation",interaction.action!=&"talk" and not interaction.execute(&"talk"))
	human.queue_free()
	var bird:=Node3D.new()
	bird.position=Vector3(0,0.65,-4.25)
	world.add_child(bird)
	bird.add_to_group("orom_bird")
	await frames(2)
	interaction.refresh_context()
	check("bird inside 4.5 metre range offers observation",interaction.target==bird and interaction.action==&"observe" and not interaction.execute(&"pickup"))
	bird.position.z=-4.65
	interaction.refresh_context()
	check("distant bird hides observation context",interaction.action!=&"observe")
	bird.queue_free()
	# Use the real scene's support collider: a scaled sphere formerly pushed
	# seated players off the exact authored chair position.
	var support_marker:=Node3D.new()
	world.add_child(support_marker)
	var scene_builder=load("res://game/main.gd").new()
	scene_builder._seat_collision(support_marker)
	scene_builder.free()
	player.position=Vector3(0,0.05,0)
	player.velocity=Vector3.ZERO
	await frames(12)
	support_marker.position=player.position
	player.sit_at(support_marker.global_position,0.0)
	var seat_start:=player.position
	player.yaw=0.75
	await frames(60)
	check("real chair support preserves seated position and facing",Vector2(player.position.x-seat_start.x,player.position.z-seat_start.z).length()<0.02 and player.seated_facing==0.0 and player.yaw==0.75,player.position-seat_start)
	player.stand_up()
	support_marker.queue_free()
	player.position=Vector3(0,0.05,0)
	player.velocity=Vector3.ZERO
	player.yaw=0.0
	# Camera sweeps a sphere between head and orbit distance.
	player.pitch=0
	player.first_person=false
	var back:=box(Vector3(0,1.5,1.9),Vector3(2.5,3,0.15))
	await frames(55)
	check("third person stops before camera obstruction",player.spring_arm.get_hit_length()<1.85,player.spring_arm.get_hit_length())
	back.queue_free()
	await frames(2)
	var skipping:=stone(Vector3(3,0.30,-4))
	await frames(1)
	skipping.pick_up()
	skipping.release(Transform3D(Basis.IDENTITY,Vector3(3,0.30,-4)),Vector3(0,-0.7,-10))
	await frames(75)
	check("shallow fast stone actually skips",skipping.skips>=1,skipping.skips)
	check("water entry emits visible ripple event",splashes>=1,splashes)
	var sinking:=stone(Vector3(-3,0.3,-4))
	await frames(1)
	sinking.pick_up()
	sinking.release(Transform3D(Basis.IDENTITY,Vector3(-3,0.3,-4)),Vector3(0,-4,-0.3))
	await frames(50)
	check("steep slow stone sinks without false skip",sinking.submerged and sinking.skips==0 and sinking.position.y<0,sinking.position.y)
	var passed:=true
	for entry in checks: passed=passed and entry.passed
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/interaction.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string},"\t"))
	if passed: print("OROM_INTERACTION_OK")
	quit(0 if passed else 1)
