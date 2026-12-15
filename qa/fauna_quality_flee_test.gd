extends SceneTree
## Native imported goat/capsule at an actual mid-distance observer. Fixed24
## render-simulation cadence exposes valid flee travel between visual poses;
## this is a logic/contact regression, never a rendering or device FPS claim.
const Goat=preload("res://game/rural_goat.gd")
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const SAMPLE_FRAMES:=48

class ClearRoute:
	extends Node3D
	var stream:Node3D
	var player:Node3D
	var contacts:Array[Dictionary]=[]
	func steer(_animal:CharacterBody3D,desired:Vector3) -> Vector3:return desired
	func observer_distance(at:Vector3) -> float:
		return Vector2(at.x-player.global_position.x,at.z-player.global_position.z).length()
	func hoof_contact(id:String,at:Vector3,speed:float) -> void:
		contacts.append({"id":id,"position":at,"speed":speed,"physics_frame":Engine.get_physics_frames()})

var world:Node3D
var goat:CharacterBody3D
var route:ClearRoute
var validator:Node3D
var state:Dictionary
var base:=0.0
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var process_deltas:Array[float]=[]
var measuring:=false
var run_tag:=""

func _initialize() -> void:_run.call_deferred()

func _process(delta:float) -> bool:
	if measuring:process_deltas.append(delta)
	return false

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:
		await process_frame
		await create_timer(0.0).timeout

func contract() -> Dictionary:
	var row:Dictionary=goat.record;var keys:Array=row.keys();keys.sort()
	var durable:Dictionary={}
	for key in ["id","index","goal","state","hunger","thirst","fatigue","phase","until"]:durable[key]=row[key]
	return {"keys":keys,"durable":durable,"other_rows":[state.goats[1].duplicate(true),state.goats[2].duplicate(true),state.goats[3].duplicate(true)]}

func _run() -> void:
	Engine.max_fps=0
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):run_tag=argument.get_slice("=",1)
	if not run_tag.is_empty():
		for i in run_tag.length():
			var code:=run_tag.unicode_at(i)
			if not ((code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122) or code in [45,95]):
				push_error("Flee QA run tag requires letters, digits, hyphen or underscore");quit(2);return
	base=Layout.walk_height(365,1380)
	world=Node3D.new();root.add_child(world)
	var terrain:=StaticBody3D.new();terrain.collision_layer=1
	var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new()
	shape.set_faces(PackedVector3Array([Vector3(354,base,1360),Vector3(378,base,1360),Vector3(354,base,1394),Vector3(378,base,1360),Vector3(378,base,1394),Vector3(354,base,1394)]))
	collision.shape=shape;terrain.add_child(collision);world.add_child(terrain)
	var observer:=Node3D.new();observer.position=Vector3(390,base+1.5,1380);world.add_child(observer)
	route=ClearRoute.new();route.player=observer;world.add_child(route)
	validator=Fauna.new();state=validator.default_state()
	var row:Dictionary=state.goats[0]
	row.position=Vector3(365,base+.018,1380);row.goal=row.position;row.state="rest";row.yaw=0.0;row.until=300.0
	goat=Goat.new();goat.manager=route;goat.record=row;goat.position=row.position;world.add_child(goat)
	await frames(30)
	check("actual imported skin and original native capsule settle on the fixture",goat.skeleton!=null and goat.skeleton.get_bone_count()==15 and goat.is_on_floor() and goat.collision_layer==4 and goat.collision_mask==(1|4|16))
	# Stage a flee destination once; native acceleration, ordinary manager
	# steering and _process animation determine all subsequent motion/contact.
	row.goal=Vector3(365,base+.018,1368);row.state="flee";row.arrived=false
	var durable:=var_to_bytes(contract())
	await frames(18) # Allow normal4m/s² acceleration to reach the2.2m/s flee speed.
	var first:Dictionary=goat.gait_diagnostics()
	var first_contacts:=route.contacts.size()
	var start:Vector3=goat.global_position;var previous:=start
	var max_step:=0.0;var max_reach_error:=0.0;var max_stance_error:=0.0;var min_clearance:=INF
	var minimum_distance:=INF;var maximum_distance:=0.0;var supported_poses:=0;var finite:=true;var stayed_physical:=true
	var previous_poses:=int(first.get("pose_calls",0))
	measuring=true
	for frame in SAMPLE_FRAMES:
		await frames(1)
		var diagnostics:Dictionary=goat.gait_diagnostics();var feet:Array=goat.foot_positions()
		var fresh:=int(diagnostics.get("pose_calls",0))>previous_poses
		previous_poses=int(diagnostics.get("pose_calls",0))
		var distance:float=route.observer_distance(goat.global_position)
		minimum_distance=minf(minimum_distance,distance);maximum_distance=maxf(maximum_distance,distance)
		max_step=maxf(max_step,previous.distance_to(goat.global_position));previous=goat.global_position
		stayed_physical=stayed_physical and goat.visible and goat.is_on_floor() and goat.is_physics_processing() and goat.collision_mask==(1|4|16)
		for foot:Dictionary in feet:
			finite=finite and (foot.position as Vector3).is_finite() and (foot.target as Vector3).is_finite() and (foot.anchor as Vector3).is_finite()
			if fresh:
				max_reach_error=maxf(max_reach_error,(foot.position as Vector3).distance_to(foot.target))
				if foot.supported and foot.stance:
					supported_poses+=1
					max_stance_error=maxf(max_stance_error,Vector2(foot.position.x-foot.anchor.x,foot.position.z-foot.anchor.z).length())
					min_clearance=minf(min_clearance,foot.position.y-base)
		observations.append({"frame":frame,"position":goat.global_position,"velocity":goat.velocity,"observer_distance_m":distance,"fresh_pose":fresh,"feet":feet,"gait":diagnostics})
	measuring=false
	var last:Dictionary=goat.gait_diagnostics()
	var counters:Dictionary={}
	for key in ["rays","solves","pose_calls","contact_resets","rejected_landings","touchdowns","solve_usec"]:counters[key]=int(last.get(key,0))-int(first.get(key,0))
	check("native process cadence really is fixed24, separate from performance evidence",process_deltas.size()>=SAMPLE_FRAMES-1 and process_deltas.all(func(delta:float):return absf(delta-1.0/24.0)<.0001),{"count":process_deltas.size(),"first":process_deltas[0] if not process_deltas.is_empty() else -1.0})
	check("visible mid-distance flee uses actual supported continuous travel",stayed_physical and minimum_distance>=24.0 and maximum_distance<36.0 and goat.global_position.distance_to(start)>3.8 and max_step<.16,{"travel_m":goat.global_position.distance_to(start),"largest_render_step_m":max_step,"observer_min_m":minimum_distance,"observer_max_m":maximum_distance})
	check("legitimate visible flee travel does not reset contact locks",int(counters.contact_resets)==0,counters)
	check("flee poses retain finite bounded leg reach and supported soles",finite and supported_poses>=12 and max_reach_error<.14 and max_stance_error<.055 and min_clearance>-.018,{"fresh_supported_foot_samples":supported_poses,"max_reach_error_m":max_reach_error,"max_stance_error_xz_m":max_stance_error,"minimum_supported_sole_clearance_m":min_clearance})
	var contacts:Array=[];var real_contacts:=true
	for i in range(first_contacts,route.contacts.size()):
		var event:Dictionary=route.contacts[i];contacts.append(event)
		real_contacts=real_contacts and (event.position as Vector3).is_finite() and absf(event.position.y-base)<.025 and float(event.speed)>.12
	check("mid-distance fleeing completes real supported touchdown callbacks",contacts.size()>=4 and int(counters.touchdowns)==contacts.size() and real_contacts,{"callbacks":contacts.size(),"touchdowns":counters.touchdowns,"events":contacts})
	check("flee visibility updates remain bounded",int(counters.pose_calls)>0 and int(counters.pose_calls)<=SAMPLE_FRAMES and int(counters.rays)<=int(counters.pose_calls)*12,counters)
	check("gait preserves four IDs, v1 save fields, needs and flee destination",var_to_bytes(contract())==durable and validator.valid_state(state) and state.version==1 and state.goats.size()==4)
	var failed:int=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var output:="res://build/fauna-quality-flee"+("-"+run_tag if not run_tag.is_empty() else "")+".json"
	var file:=FileAccess.open(output,FileAccess.WRITE)
	file.store_string(JSON.stringify({"failed":failed,"checks":checks,"first":first,"last":last,"counter_deltas":counters,"observations":observations,"engine":Engine.get_version_info(),"physics_ticks_per_second":Engine.physics_ticks_per_second,"process_deltas":process_deltas,
		"scope":"One actual imported Goat/capsule on a disclosed native collision plane; true25m-side observer; single flee goal through clear-route adapter. Ordinary native physics and _process animation at fixed24 simulation cadence. No direct animate/contact calls, render benchmark, audio listening or device FPS claim."},"  "));file.close()
	world.queue_free();validator.free();await frames(12)
	print("OROM_FAUNA_QUALITY_FLEE_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
