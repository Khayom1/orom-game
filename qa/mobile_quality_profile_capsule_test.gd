extends SceneTree
## Exact tilted-pose preservation plus native capsule collision/setter evidence.
## No changed tick rate, missing contact query, synthetic timing, or A35 claim.
const Motion=preload("res://game/swim_motion.gd")
const NPC=preload("res://game/npc.gd")
const SOURCES:=["game/swim_motion.gd","game/npc.gd","game/player.gd","qa/mobile_quality_profile_capsule_test.gd"]

class CountedShape extends CollisionShape3D:
	var transform_notifications:=0
	func _ready()->void:set_notify_local_transform(true)
	func _notification(what:int)->void:
		if what==NOTIFICATION_LOCAL_TRANSFORM_CHANGED:transform_notifications+=1

var world:Node3D
var checks:Array[Dictionary]=[]
var source_hashes:Dictionary={}

func _initialize()->void:run.call_deferred()
func check(label:String,okay:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":okay,"detail":detail})
	print(("PASS " if okay else "FAIL ")+label+" "+str(detail))
func original(height:float,heading:float,pitch:float)->Transform3D:
	var rotation:=Basis(Vector3.UP,heading+PI)*Basis(Vector3.RIGHT,pitch)
	var hips:=Vector3(0,.90,0)
	var center:=hips+Basis(Vector3.UP,heading+PI)*Basis(Vector3.RIGHT,pitch)*(Vector3(0,height*.5,0)-hips)
	return Transform3D(rotation,center)
func box(at:Vector3,size:Vector3,angle:float=0)->void:
	var body:=StaticBody3D.new();body.position=at;body.rotation.z=angle
	var shape:=BoxShape3D.new();shape.size=size
	var collision:=CollisionShape3D.new();collision.shape=shape;body.add_child(collision);world.add_child(body)
func hits(shape:CapsuleShape3D,pose:Transform3D)->Array[int]:
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.transform=pose;query.collision_mask=1
	var ids:Array[int]=[]
	for hit:Dictionary in world.get_world_3d().direct_space_state.intersect_shape(query,32):ids.append(int(hit.collider_id))
	ids.sort();return ids
func sweep(shape:CapsuleShape3D,pose:Transform3D,movement:Vector3)->PackedFloat32Array:
	var query:=PhysicsShapeQueryParameters3D.new();query.shape=shape;query.transform=pose;query.motion=movement;query.collision_mask=1
	return world.get_world_3d().direct_space_state.cast_motion(query)

func run()->void:
	for source:String in SOURCES:source_hashes[source]=FileAccess.get_sha256("res://"+source)
	var motion:=Motion.new();var tilted_exact:=true;var upright_volume:=true;var unchanged_samples:=0
	for height:float in [1.70,1.74]:
		for heading:float in [-12.0,-PI,-1.2,0.0,.2,PI*.5,PI,12.0]:
			for pitch:float in [-1.16,-.4,-.000001,-.00000001,0.0,.00000001,.000001,.4,1.16]:
				motion.pitch=pitch
				var expected:=original(height,heading,pitch)
				var actual:Transform3D=motion.capsule_transform(height,heading)
				if pitch!=0.0:
					tilted_exact=tilted_exact and actual==expected;unchanged_samples+=1
				else:
					upright_volume=upright_volume and actual.basis==Basis.IDENTITY and actual.origin.distance_to(expected.origin)<.000001 and actual.basis.y==expected.basis.y
	check("all nonzero swim pitches retain the original exact transform, including 1e-8 radians",tilted_exact,{"exact_samples":unchanged_samples})
	check("upright capsule retains the same centre, longitudinal axis, radius and height at every heading",upright_volume)
	world=Node3D.new();root.add_child(world)
	box(Vector3(0,-.5,0),Vector3(30,1,30))
	box(Vector3(1,1,0),Vector3(.3,2,4))
	box(Vector3(-4,1,-.85),Vector3(4,2,.4))
	box(Vector3(-4,1,.85),Vector3(4,2,.4))
	box(Vector3(5,.25,0),Vector3(4,.4,4),.18)
	await physics_frame;await process_frame
	var same_hits:=true;var same_sweep:=true;var query_pairs:=0;var maximum_fraction_error:=0.0
	for height:float in [1.70,1.74]:
		var shape:=CapsuleShape3D.new();shape.radius=.30 if height==1.70 else .29;shape.height=height
		for at:Vector3 in [Vector3(0,.02,0),Vector3(.61,.02,0),Vector3(.76,.02,0),Vector3(-4,.02,0),Vector3(-4,.02,.4),Vector3(5,.7,0)]:
			for heading:float in [-PI,-1.2,0.0,.2,PI*.5,PI]:
				for pitch:float in [0.0,.00000001,.4,1.16]:
					motion.pitch=pitch
					var prior:=original(height,heading,pitch);prior.origin+=at
					var candidate:Transform3D=motion.capsule_transform(height,heading);candidate.origin+=at
					same_hits=same_hits and hits(shape,prior)==hits(shape,candidate)
					for travel:Vector3 in [Vector3(0,-.2,0),Vector3(1.5,0,0),Vector3(0,0,1.5)]:
						var first:=sweep(shape,prior,travel);var second:=sweep(shape,candidate,travel)
						var difference:=maxf(absf(first[0]-second[0]),absf(first[1]-second[1]))
						maximum_fraction_error=maxf(maximum_fraction_error,difference)
						same_sweep=same_sweep and difference<.00001
					query_pairs+=1
	check("native floor, wall, doorway and slope overlap identities stay identical",same_hits,{"query_pairs":query_pairs})
	check("native collision sweep fractions stay equivalent for both actual capsule sizes",same_sweep,{"max_fraction_error":maximum_fraction_error,"sweeps":query_pairs*3})
	var actor:=NPC.new();actor.visuals_enabled=false;actor.actor_id="capsule_guard_probe";actor.position=Vector3(10,3,0)
	world.add_child(actor);actor.set_physics_process(false)
	var old:CollisionShape3D=actor.collision_shape
	var counted:=CountedShape.new();counted.shape=old.shape;counted.transform=old.transform
	actor.remove_child(old);old.free();actor.add_child(counted);actor.collision_shape=counted
	counted.transform_notifications=0
	for index in 64:
		actor.facing=float(index)*.1;actor.sync_swim_collision()
	check("real NPC collision synchronization performs no native transform writes for upright heading changes",counted.transform_notifications==0,counted.transform_notifications)
	actor.swim_motion.pitch=.00000001;actor.sync_swim_collision()
	check("an arbitrarily small nonzero tilt still reaches the actual CollisionShape",counted.transform_notifications==1 and counted.transform==original(NPC.BODY_HEIGHT,actor.facing,.00000001),counted.transform_notifications)
	counted.transform_notifications=0
	for index in 64:actor.sync_swim_collision()
	check("repeated identical tilted state skips redundant writes without erasing its pose",counted.transform_notifications==0 and counted.transform==original(NPC.BODY_HEIGHT,actor.facing,.00000001),counted.transform_notifications)
	for index in 16:
		actor.facing+=.07;actor.sync_swim_collision()
	check("every distinct tilted heading still updates the physical shape",counted.transform_notifications==16,counted.transform_notifications)
	actor.swim_motion.pitch=0.0;actor.sync_swim_collision()
	check("transition to dry returns the original supported upright volume",counted.transform.basis==Basis.IDENTITY and counted.position==Vector3(0,NPC.BODY_HEIGHT*.5,0))
	check("physics cadence remains the shipping 60 Hz",Engine.physics_ticks_per_second==60 and Engine.time_scale==1.0)
	var stable:=true
	for source:String in SOURCES:stable=stable and source_hashes[source]==FileAccess.get_sha256("res://"+source)
	check("all tested sources remain unchanged",stable)
	var okay:=checks.all(func(row):return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/mobile-quality-capsule.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":okay,"checks":checks,"source_hashes":source_hashes,"source_unchanged":stable,"engine":Engine.get_version_info(),"scope":"Native geometric/overlap/sweep and actual NPC CollisionShape notification evidence. Retained full-body swimming, movement and obstacle gates are separate; no render or hardware FPS claim."},"\t"))
	world.queue_free()
	for i in 4:await process_frame
	print("OROM_MOBILE_QUALITY_CAPSULE_"+("OK" if okay else "FAIL"));quit(0 if okay else 1)
