extends SceneTree
## Real NPC collision/buoyancy in a disclosed elevated test basin, plus native
## skinned network replicas. Replica checks exercise presentation APIs, not a
## fabricated socket/Android result; the retained ENet gates cover transport.
const NPC=preload("res://game/npc.gd")
const Remote=preload("res://game/remote_guest.gd")
const Player=preload("res://game/player.gd")
const Visual=preload("res://game/character_visual.gd")
const SOURCES:=["game/npc.gd","game/remote_guest.gd","game/product_world.gd","game/player.gd","game/character_visual.gd","game/swim_motion.gd","game/swim_pose.gd"]

class Basin extends Node3D:
	var player:CharacterBody3D
	var lodges:Node3D
	var humans:Array[CharacterBody3D]=[]
	var rain:=0.0
	var wind:=.2
	func ground(_x:float,_z:float)->float:return 17.0

var world:Node3D
var basin:Basin
var observer:CharacterBody3D
var actor:CharacterBody3D
var checks:Array[Dictionary]=[]
var before:Dictionary={}
var steps:Array[Dictionary]=[]

func _initialize()->void:run.call_deferred()
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func frames(count:int)->void:
	for i in count:await physics_frame
func alignment(body:CharacterBody3D)->Dictionary:
	var shape:CollisionShape3D=body.collision_shape
	var visual:Node3D=body.avatar
	var height:float=(shape.shape as CapsuleShape3D).height
	var centre:Vector3=visual.body.global_transform*Vector3(0,height*.5,0)
	return {"centre_error_m":shape.global_position.distance_to(centre),"axis_dot":shape.global_basis.y.normalized().dot(visual.body.global_basis.y.normalized())}
func pose_replica(body:CharacterBody3D,active:bool,heading:float,delta:float=1.0/60.0)->void:
	body.prepare_network_swim(delta,active)
	body.avatar.update_motion(delta,body.velocity,false,body.in_water,not active,heading,false)
	body.sync_swim_collision()

func record_step(at:Vector3,_yaw:float,side:float,wet:bool)->void:
	var row:={"at":at,"wet":wet,"swimming":actor.swimming}
	if actor.swimming:
		var rig:Skeleton3D=actor.avatar.skeleton
		var bone:=rig.find_bone("Bip01 "+("L" if side<0 else "R")+" Hand")
		var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(bone).origin
		var surface:float=actor.water_surface_at(hand.x,hand.z)
		row.projection_error=at.distance_to(Vector3(hand.x,surface,hand.z))
		row.hand_gap=absf(hand.y-surface)
	steps.append(row)

func run()->void:
	for source:String in SOURCES:before[source]=FileAccess.get_sha256("res://"+source)
	world=Node3D.new();root.add_child(world)
	var floor_body:=StaticBody3D.new();floor_body.position=Vector3(0,16.5,0)
	var floor_shape:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(40,1,40)
	floor_shape.shape=box;floor_body.add_child(floor_shape);world.add_child(floor_body)
	observer=Player.new();observer.position=Vector3(8,23,4)
	observer.terrain_height=func(_x:float,_z:float)->float:return 17.0
	observer.water_bed_height=func(_x:float,_z:float)->float:return 17.0
	observer.water_height=func(_x:float,_z:float)->float:return 20.0
	world.add_child(observer);observer.set_physics_process(false)
	basin=Basin.new();basin.player=observer;world.add_child(basin)
	actor=NPC.new();actor.ecosystem=basin;actor.model_index=4;actor.actor_id="swim_fixture"
	actor.position=Vector3(0,18.90,4);world.add_child(actor);basin.humans.append(actor)
	actor.state="walk";actor._decision_timer=1000;actor._last_position=actor.position
	actor.route.assign([Vector3(0,17,-9)])
	actor.stepped.connect(record_step)
	var start:Vector3=actor.position
	await frames(180)
	check("NPC obtains elevated water and true bed from the actual local Player provider",actor.swimming and actor.in_water and is_equal_approx(actor.water_level,20.0) and is_equal_approx(actor.swim_motion.depth,3.0),actor.swim_motion.diagnostics())
	check("NPC physically swims along its route without touching the basin floor",actor.position.distance_to(start)>2.7 and not actor.is_on_floor() and Vector2(actor.velocity.x,actor.velocity.z).length()>.95,actor.position)
	var head:float=actor.avatar.head_position_world().y-actor.water_level
	check("Moving imported NPC head remains above the local water surface",head>.04 and head<.48,head)
	check("NPC buoyancy settles to the shared moving draft",absf(actor.position.y-actor.swim_motion.float_target())<.08,{"feet":actor.position.y,"target":actor.swim_motion.float_target()})
	var moving_contacts:=steps.filter(func(row):return row.swimming)
	check("Moving NPC stroke events come from evaluated hands on local water",moving_contacts.size()>=2 and moving_contacts.all(func(row):return row.wet and absf(row.at.y-20.0)<.001 and row.projection_error<.001 and row.hand_gap<.32),moving_contacts)
	var contact_alignment:=alignment(actor)
	check("Moving NPC capsule follows the same hip transform as its real skin",contact_alignment.centre_error_m<.001 and contact_alignment.axis_dot>.9999,contact_alignment)
	var turn_start:Vector3=actor.position
	actor.route.assign([turn_start+Vector3(8,0,0)])
	var max_gap:=0.0;var min_dot:=1.0
	for i in 90:
		await frames(1);contact_alignment=alignment(actor)
		max_gap=maxf(max_gap,contact_alignment.centre_error_m);min_dot=minf(min_dot,contact_alignment.axis_dot)
	check("A nearby NPC actually turns and swims across the previous heading",actor.position.x>turn_start.x+1.15 and actor.swimming,actor.position-turn_start)
	check("Inclined capsule and skin remain aligned throughout the near turn",max_gap<.001 and min_dot>.9999,{"maximum_centre_m":max_gap,"minimum_axis_dot":min_dot})
	actor.route.clear();steps.clear();await frames(180)
	head=actor.avatar.head_position_world().y-actor.water_level
	check("Idle NPC treads with stable head clearance and zero travel",actor.swimming and not actor.is_on_floor() and Vector2(actor.velocity.x,actor.velocity.z).length()<.02 and head>.08 and head<.42,{"head_above_water":head,"velocity":actor.velocity})
	check("Idle draft and capsule return upright smoothly",actor.swim_motion.pitch<.03 and absf(actor.position.y-actor.swim_motion.float_target())<.06,actor.swim_motion.diagnostics())
	check("Idle treading still makes real hand contacts without distance footsteps",steps.size()>=2 and steps.all(func(row):return row.swimming and row.wet and absf(row.at.y-20.0)<.001 and row.projection_error<.001 and row.hand_gap<.32),steps)
	observer.water_height=func(_x:float,_z:float)->float:return -INF
	await frames(150)
	check("Explicit dry provider ends swimming and gravity reaches actual support",not actor.swimming and not actor.in_water and actor.is_on_floor() and absf(actor.position.y-17.0)<.04,actor.position)
	contact_alignment=alignment(actor)
	check("Exit leaves no residual prone shape or skin pose",actor.swim_motion.weight==0.0 and contact_alignment.centre_error_m<.001 and actor.collision_shape.global_basis.y.dot(Vector3.UP)>.9999,contact_alignment)
	observer.water_height=func(_x:float,_z:float)->float:return 17.42
	await frames(5)
	check("Actual42cm elevated shallow water remains supported wading",actor.in_water and not actor.swimming and actor.is_on_floor() and absf(actor.swim_motion.depth-.42)<.03,actor.swim_motion.diagnostics())
	steps.clear();actor.route.assign([actor.position+Vector3(4,0,0)])
	await frames(100)
	check("Wading NPC route movement is capped below dry running",actor.in_water and not actor.swimming and actor.is_on_floor() and Vector2(actor.velocity.x,actor.velocity.z).length()<=1.11,actor.velocity)
	check("Wet NPC footsteps follow elevated local water rather than world zero",steps.any(func(row):return row.wet and row.at.y>16.9),steps)
	observer.water_height=func(_x:float,_z:float)->float:return NAN
	await frames(3)
	check("Invalid local water cannot poison NPC physics or remain active",not actor.swimming and not actor.in_water and actor.position.is_finite() and actor.velocity.is_finite())
	observer.water_height=func(_x:float,_z:float)->String:return "invalid"
	await frames(3)
	check("Nonnumeric water remains dry for inherited NPC locomotion",not actor.swimming and not actor.in_water and not is_finite(actor.water_surface_at(0,0)))
	actor.set_physics_process(false)
	var replica:=Remote.new();replica.position=Vector3(8,18.93,0);world.add_child(replica)
	var visual:=Visual.new();visual.model_index=1;replica.add_child(visual);replica.avatar=visual
	replica.velocity=Vector3(0,.12,-1.8)
	var fixed_position:Vector3=replica.position;var fixed_velocity:Vector3=replica.velocity
	for i in 90:pose_replica(replica,true,0)
	check("Remote swim presentation never integrates owner position or velocity",replica.position==fixed_position and replica.velocity==fixed_velocity and replica.swimming)
	contact_alignment=alignment(replica)
	check("Authoritative remote swim flag creates a matching inclined skin and collider",replica.swim_motion.pitch>.9 and contact_alignment.centre_error_m<.001 and contact_alignment.axis_dot>.9999,contact_alignment)
	await frames(2)
	var axis:Vector3=replica.collision_shape.global_basis.y.normalized()
	var tip:Vector3=replica.collision_shape.global_position+axis*.58
	var across:=Vector3(axis.z,0,-axis.x).normalized()
	var probe:=PhysicsRayQueryParameters3D.create(tip+across*1.2,tip-across*1.2,4)
	probe.exclude=[actor.get_rid()]
	var hit:=world.get_world_3d().direct_space_state.intersect_ray(probe)
	check("Physics ray reaches the inclined replica outside its old upright footprint",not hit.is_empty() and hit.collider==replica and Vector2(tip.x-replica.position.x,tip.z-replica.position.z).length()>.40,hit.get("position",Vector3.ZERO))
	max_gap=0;min_dot=1
	for i in 60:
		pose_replica(replica,true,PI*.5);contact_alignment=alignment(replica)
		max_gap=maxf(max_gap,contact_alignment.centre_error_m);min_dot=minf(min_dot,contact_alignment.axis_dot)
	check("Replica turn blends skin and capsule together without client buoyancy",max_gap<.001 and min_dot>.9999 and replica.position==fixed_position and replica.velocity==fixed_velocity,{"maximum_centre_m":max_gap,"minimum_axis_dot":min_dot})
	check("Remote swimming cannot blend a falling or walking animation",replica.avatar.active_clip not in ["walk","run","stroll"] and replica.avatar.jump_phase==&"grounded",replica.avatar.active_clip)
	for i in 60:pose_replica(replica,false,PI*.5)
	check("Authoritative swim exit restores the upright remote shape without movement",replica.swim_motion.weight==0 and replica.collision_shape.global_basis.y.dot(Vector3.UP)>.9999 and replica.position==fixed_position and replica.velocity==fixed_velocity)
	await frames(2)
	check("Physics server clears the old prone contact after the dry snapshot",world.get_world_3d().direct_space_state.intersect_ray(probe).is_empty())
	fixed_position=actor.position;fixed_velocity=actor.velocity
	for i in 90:pose_replica(actor,true,-PI*.5)
	contact_alignment=alignment(actor)
	check("Beach NPC replica obeys host swim flag despite a dry local provider",actor.swimming and actor.swim_motion.weight==1 and contact_alignment.centre_error_m<.001 and contact_alignment.axis_dot>.9999 and actor.position==fixed_position and actor.velocity==fixed_velocity,contact_alignment)
	for i in 60:pose_replica(actor,false,0)
	check("Beach replica also clears stale swim blend on the next authoritative dry state",not actor.swimming and actor.swim_motion.weight==0 and actor.collision_shape.global_basis.y.dot(Vector3.UP)>.9999 and actor.position==fixed_position)
	var after:Dictionary={}
	for source:String in SOURCES:after[source]=FileAccess.get_sha256("res://"+source)
	var passed:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/npc-swimming.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"engine":Engine.get_version_info().string,"source_before":before,"source_after":after,"source_stable":before==after,"scope":"Disclosed elevated physical basin, actual NPC routes/buoyancy/collision/imported skin, and presentation-only skinned replica APIs. No network/Android/hardware performance claim."},"\t"))
	world.queue_free();await process_frame;await process_frame
	print("OROM_NPC_SWIMMING_OK" if passed else "OROM_NPC_SWIMMING_FAILED");quit(0 if passed else 1)
