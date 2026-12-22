extends SceneTree
## Actual capsule + imported skin on flat and cross-slope collision fixtures.
## The small manager deliberately supplies a clear straight route: navigation
## and production-world drinking/save/LAN have separate unchanged gates.
const Goat=preload("res://game/rural_goat.gd")
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const KEYS=["front_L","rear_L","front_R","rear_R"]
const SOLES=[Vector3(-.185,.003,-.413),Vector3(-.185,.003,.407),Vector3(.185,.003,-.413),Vector3(.185,.003,.407)]
class ClearRoute:
	extends Node3D
	var stream:Node3D
	var player:Node3D
	var contacts:=0
	func steer(_goat:CharacterBody3D,desired:Vector3) -> Vector3:return desired
	func observer_distance(_at:Vector3) -> float:return 0.0
	func hoof_contact(_id:String,_at:Vector3,_speed:float) -> void:contacts+=1

var world:Node3D
var goat:CharacterBody3D
var checks:Array=[]
var scenarios:Array=[]
var raw:Array=[]
var ground_base:=0.0
var slope:=Vector2.ZERO
var marker_local:Array[Vector3]=[]
var lower_ids:Array[int]=[]

func _initialize() -> void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail});print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func height(at:Vector3) -> float:return ground_base+(at.x-365.0)*slope.x+(at.z-1380.0)*slope.y
func frames(count:int) -> void:
	for i in count:
		await process_frame
		await create_timer(0.0).timeout
func setup_case(pitch_roll:Vector2) -> void:
	slope=pitch_roll;ground_base=Layout.walk_height(365,1380)
	world=Node3D.new();root.add_child(world)
	var ground:=StaticBody3D.new();var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new()
	var vertices:=PackedVector3Array()
	for x in range(349,382):
		for z in range(1363,1396):
			var a:=Vector3(x,0,z);a.y=height(a)
			var b:=Vector3(x+1,0,z);b.y=height(b)
			var c:=Vector3(x,0,z+1);c.y=height(c)
			var d:=Vector3(x+1,0,z+1);d.y=height(d)
			vertices.append_array(PackedVector3Array([a,b,c,b,d,c]))
	shape.set_faces(vertices);collision.shape=shape;ground.add_child(collision);world.add_child(ground)
	var route:=ClearRoute.new();world.add_child(route)
	var defaults:=Fauna.new();var row:Dictionary=defaults.default_state().goats[0];defaults.free()
	row.position=Vector3(365,ground_base+.018,1380);row.goal=row.position;row.state="rest";row.yaw=0.0;row.until=300.0
	goat=Goat.new();goat.manager=route;goat.record=row;goat.position=row.position;world.add_child(goat)
	marker_local.clear();lower_ids.clear()
	for i in KEYS.size():
		var bone:int=goat.skeleton.find_bone(KEYS[i]+"_lower")
		lower_ids.append(bone);marker_local.append(goat.skeleton.get_bone_global_rest(bone).affine_inverse()*SOLES[i])
	await frames(55)

func feet() -> Array[Vector3]:
	var result:Array[Vector3]=[]
	for i in lower_ids.size():result.append(goat.skeleton.global_transform*goat.skeleton.get_bone_global_pose(lower_ids[i])*marker_local[i])
	return result

func measure(label:String,count:int,moving:bool) -> Dictionary:
	var min_clear:=INF;var max_clear:=-INF;var max_step:=0.0;var max_slip:=0.0
	var previous:Vector3=goat.global_position;var previous_feet:=feet();var supported_samples:=0;var penetration_samples:=0
	var stance_error:=0.0;var stance_samples:=0;var idle_gap:=0.0
	var start:Vector3=goat.global_position
	for frame in count:
		await frames(1)
		var now:=feet();var sample:Array=[]
		max_step=maxf(max_step,previous.distance_to(goat.global_position));previous=goat.global_position
		for i in now.size():
			var clearance:float=now[i].y-height(now[i]);min_clear=minf(min_clear,clearance);max_clear=maxf(max_clear,clearance)
			if clearance<-.012:penetration_samples+=1
			if absf(clearance)<.035:
				supported_samples+=1
				if absf(previous_feet[i].y-height(previous_feet[i]))<.035:
					max_slip=maxf(max_slip,Vector2(now[i].x-previous_feet[i].x,now[i].z-previous_feet[i].z).length())
			if not moving:idle_gap=maxf(idle_gap,absf(clearance))
			sample.append({"foot":KEYS[i],"x":now[i].x,"y":now[i].y,"z":now[i].z,"clearance_m":clearance})
		if goat.has_method("foot_positions"):
			for foot:Dictionary in goat.foot_positions():
				if foot.stance and foot.supported:
					stance_samples+=1
					stance_error=maxf(stance_error,Vector2(foot.position.x-foot.anchor.x,foot.position.z-foot.anchor.z).length())
		raw.append({"scenario":label,"frame":frame,"body":[goat.global_position.x,goat.global_position.y,goat.global_position.z],"feet":sample})
		previous_feet=now
	var report:={"name":label,"frames":count,"travel_m":goat.global_position.distance_to(start),"largest_capsule_step_m":max_step,
		"minimum_sole_clearance_m":min_clear,"maximum_sole_clearance_m":max_clear,"penetration_samples":penetration_samples,
		"supported_marker_samples":supported_samples,"largest_low_contact_motion_m":max_slip,"max_idle_gap_m":idle_gap,
		"stance_samples":stance_samples,"max_stance_target_error_xz_m":stance_error,
		"gait":goat.gait_diagnostics() if goat.has_method("gait_diagnostics") else {}}
	scenarios.append(report);return report

func _run() -> void:
	Engine.max_fps=0
	for surface in [{"name":"flat","slope":Vector2.ZERO},{"name":"cross_slope","slope":Vector2(.14,-.16)}]:
		await setup_case(surface.slope)
		var idle:Dictionary=await measure(surface.name+"_idle",30,false)
		check(surface.name+" idle sole markers follow actual collision",idle.max_idle_gap_m<.035,idle)
		var target:Vector3=goat.global_position+Vector3(0,0,-5.5);target.y=height(target)
		goat.record.state="walk";goat.record.goal=target;goat.record.arrived=false
		await frames(35)
		var walking:Dictionary=await measure(surface.name+"_walk",300,true)
		check(surface.name+" actual capsule advances continuously",walking.travel_m>3.0 and walking.largest_capsule_step_m<.07,walking.travel_m)
		check(surface.name+" no sole marker tunnels through support",walking.minimum_sole_clearance_m>-.018,walking.minimum_sole_clearance_m)
		check(surface.name+" planted world targets retained",walking.stance_samples>100 and walking.max_stance_target_error_xz_m<.025,walking.max_stance_target_error_xz_m)
		goat.record.goal=goat.global_position;goat.record.state="rest"
		await frames(90)
		var resting:Dictionary=await measure(surface.name+"_settled",30,false)
		check(surface.name+" stopping leaves no suspended hoof",resting.max_idle_gap_m<.035,resting.max_idle_gap_m)
		check(surface.name+" stopped feet remain still",resting.largest_low_contact_motion_m<.003,resting.largest_low_contact_motion_m)
		world.queue_free();await frames(6)
	var failed:int=checks.filter(func(row):return not row.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var file:=FileAccess.open("res://build/fauna-quality-motion.json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"failed":failed,"checks":checks,"scenarios":scenarios,"raw":raw,"engine":Engine.get_version_info(),
		"scope":"Native capsule and imported skeleton; disclosed flat/cross-slope collision fixtures, clear-route adapter; fixed simulation is not FPS evidence"},"  "));file.close()
	print("OROM_FAUNA_QUALITY_MOTION_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
