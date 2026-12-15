extends SceneTree
## Actual imported goat, ordinary capsule motion and native animation at15fps.
## Disclosed plane/observer/goals reproduce the opposing initial heading and
## later steering change seen in candidate02 refuge frames265–288. No direct
## animate/contact call; callbacks are compared with the evaluated sole after
## the native pose. Fixed simulation is not rendering or device FPS evidence.
const Goat=preload("res://game/rural_goat.gd")
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const BEARING_ASSET_SHA256S:=["eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3","d076d4f2072a6c32d0f3935b93c7a3fac8bf697f3b2a88449026a433d5b03036"]
const KEYS=["front_L","rear_L","front_R","rear_R"]
const SOLES=[Vector3(-.185,.003,-.413),Vector3(-.185,.003,.407),Vector3(.185,.003,-.413),Vector3(.185,.003,.407)]
const TEST_INDEX:=2
const SAMPLE_FRAMES:=64
const SLOPE:=Vector2(-.06,.16)

class ClearRoute:
	extends Node3D
	var stream:Node3D
	var player:Node3D
	var animal:CharacterBody3D
	var contacts:Array[Dictionary]=[]
	func steer(_animal:CharacterBody3D,desired:Vector3)->Vector3:return desired
	func observer_distance(at:Vector3)->float:
		return Vector2(at.x-player.global_position.x,at.z-player.global_position.z).length()
	func hoof_contact(id:String,at:Vector3,speed:float)->void:
		contacts.append({"id":id,"position":at,"speed":speed,"physics_frame":Engine.get_physics_frames(),"pose_calls":animal.gait_diagnostics().get("pose_calls",0)})

var world:Node3D
var goat:CharacterBody3D
var route:ClearRoute
var validator:Node3D
var state:Dictionary
var base:=0.0
var checks:Array[Dictionary]=[]
var observations:Array[Dictionary]=[]
var callback_checks:Array[Dictionary]=[]
var process_deltas:Array[float]=[]
var lower_ids:Array[int]=[]
var sole_contours:Array=[]
var measuring:=false
var run_tag:=""
var contact_cursor:=0
var finite:=true
var stayed_physical:=true
var contract_kept:=true
var max_reach:=0.0
var max_stance_xz:=0.0
var min_sole_clearance:=INF
var minimum_bearing_feet:=4
var max_step:=0.0
var travelled:=0.0
var minimum_observer:=INF
var maximum_observer:=0.0
var max_yaw_change:=0.0
var supported_stance_samples:=0
var first_yaw:=0.0
var previous:Vector3

func _initialize()->void:_run.call_deferred()
func _process(delta:float)->bool:
	if measuring:process_deltas.append(delta)
	return false
func frames(count:int)->void:
	for i in count:
		await process_frame
		await create_timer(0.0).timeout
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func height(at:Vector3)->float:return base+(at.x-365.0)*SLOPE.x+(at.z-1380.0)*SLOPE.y
func ground(at:Vector3)->Vector3:return Vector3(at.x,height(at)+.018,at.z)
func json_value(value:Variant)->Variant:
	if value is Vector3:return [value.x,value.y,value.z]
	if value is Dictionary:
		var result:Dictionary={}
		for key in value:result[str(key)]=json_value(value[key])
		return result
	if value is Array:
		var result:Array=[]
		for item in value:result.append(json_value(item))
		return result
	return value
func contract()->Dictionary:
	var row:Dictionary=goat.record;var keys:Array=row.keys();keys.sort()
	var durable:Dictionary={};var others:Array=[]
	for key in ["id","index","goal","state","hunger","thirst","fatigue","phase","until"]:durable[key]=row[key]
	for i in state.goats.size():
		if i!=TEST_INDEX:others.append(state.goats[i].duplicate(true))
	return {"keys":keys,"durable":durable,"other_rows":others}

func prepare_sole_markers()->void:
	# The actual imported toes are rigidly weighted to these lower bones.
	# Measure the16 authored bearing-ring vertices (two octagonal toes), not
	# just the centre or the runtime's narrower four-corner approximation.
	var outline:=[Vector2(-.62,-1),Vector2(.62,-1),Vector2(1,-.68),Vector2(1,.58),Vector2(.64,1),Vector2(-.64,1),Vector2(-1,.58),Vector2(-1,-.68)]
	for i in KEYS.size():
		var bone:int=goat.skeleton.find_bone(KEYS[i]+"_lower");lower_ids.append(bone)
		var inverse:Transform3D=goat.skeleton.get_bone_global_rest(bone).affine_inverse()
		var contour:Array[Vector3]=[]
		for split in [-1,1]:
			for point:Vector2 in outline:
				var rest:Vector3=SOLES[i]+Vector3(float(split)*.027+point.x*.023*.88,0,point.y*(.074 if point.y<0 else .064))
				contour.append(inverse*rest)
		sole_contours.append(contour)

func measure(label:String,count:int)->void:
	var expected:=var_to_bytes(contract())
	for frame in count:
		await frames(1)
		var feet:Array=goat.foot_positions();var diagnostics:Dictionary=goat.gait_diagnostics()
		var moved:float=goat.global_position.distance_to(previous);travelled+=moved;max_step=maxf(max_step,moved);previous=goat.global_position
		var distance:float=route.observer_distance(goat.global_position)
		minimum_observer=minf(minimum_observer,distance);maximum_observer=maxf(maximum_observer,distance)
		max_yaw_change=maxf(max_yaw_change,absf(angle_difference(first_yaw,goat.rotation.y)))
		stayed_physical=stayed_physical and goat.is_on_floor() and goat.visible and goat.is_physics_processing() and goat.collision_mask==(1|4|16)
		contract_kept=contract_kept and var_to_bytes(contract())==expected
		var bearing:=0;var geometry:Array[Dictionary]=[]
		for i in feet.size():
			var foot:Dictionary=feet[i]
			finite=finite and (foot.position as Vector3).is_finite() and (foot.target as Vector3).is_finite() and (foot.anchor as Vector3).is_finite()
			max_reach=maxf(max_reach,(foot.position as Vector3).distance_to(foot.target))
			var transform:Transform3D=goat.skeleton.global_transform*goat.skeleton.get_bone_global_pose(lower_ids[i])
			var low:=INF;var low_point:=Vector3.ZERO
			for local:Vector3 in sole_contours[i]:
				var point:Vector3=transform*local;var clearance:float=point.y-height(point)
				finite=finite and point.is_finite()
				if clearance<low:low=clearance;low_point=point
			min_sole_clearance=minf(min_sole_clearance,low)
			if foot.supported and low>=-.018 and low<=.035:bearing+=1
			if foot.supported and foot.stance:
				supported_stance_samples+=1
				max_stance_xz=maxf(max_stance_xz,Vector2(foot.position.x-foot.anchor.x,foot.position.z-foot.anchor.z).length())
			geometry.append({"key":foot.key,"lowest_bearing_point":low_point,"lowest_clearance_m":low})
		minimum_bearing_feet=mini(minimum_bearing_feet,bearing)
		while contact_cursor<route.contacts.size():
			var event:Dictionary=route.contacts[contact_cursor];contact_cursor+=1
			var selected:=-1;var nearest:=INF
			for i in feet.size():
				var gap:float=(feet[i].anchor as Vector3).distance_to(event.position)
				if gap<nearest:nearest=gap;selected=i
			var foot:Dictionary=feet[selected]
			var xz:float=Vector2(foot.position.x-event.position.x,foot.position.z-event.position.z).length()
			var source_on_plane:bool=absf(event.position.y-height(event.position))<.025
			# Existing motion/flee limits: no >18mm penetration, contact within
			#35mm of actual support, and planted XZ error below55mm. A newly
			#started swing can have stance=false while still touching, but an
			#emitted touchdown must match this evaluated, genuinely planted foot.
			var ok:bool=event.id==goat.record.id and float(event.speed)>.12 and int(event.pose_calls)==int(diagnostics.pose_calls) and nearest<.005 and foot.supported and foot.stance and xz<.055 and source_on_plane and float(geometry[selected].lowest_clearance_m)>=-.018 and float(geometry[selected].lowest_clearance_m)<=.035
			callback_checks.append({"passed":ok,"event":event,"matched_foot":foot.key,"anchor_distance_m":nearest,"evaluated_sole":foot.position,"sole_to_event_m":(foot.position as Vector3).distance_to(event.position),"sole_to_event_xz_m":xz,"lowest_clearance_m":geometry[selected].lowest_clearance_m,"stance":foot.stance,"supported":foot.supported,"sample_frame":observations.size()})
		observations.append({"scenario":label,"scenario_frame":frame,"physics_frame":Engine.get_physics_frames(),"position":goat.global_position,"velocity":goat.velocity,"yaw":goat.rotation.y,"goal":goat.record.goal,"observer_distance_m":distance,"on_floor":goat.is_on_floor(),"bearing_feet":bearing,"feet":feet,"sole_geometry":geometry,"gait":diagnostics})

func _run()->void:
	Engine.max_fps=0
	# A changed export must first pass the decoded geometry/rig contract. Keep
	# the original contour and all original motion/contact thresholds intact.
	var asset_sha:=FileAccess.get_sha256("res://assets/rural_fauna/goat.glb")
	if not BEARING_ASSET_SHA256S.has(asset_sha):
		push_error("Turn bearing recipe has no reviewed exported-mesh contract for "+asset_sha);quit(2);return
	check("authored bearing contour belongs to the reviewed exported mesh",true,{"asset_sha256":asset_sha,"contract_checker":"tools/fauna_quality_mesh_contract.py","scope":"Exported geometry/rig binding; motion and support still require the original native observations below."})
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-quality-run="):run_tag=argument.get_slice("=",1)
	for i in run_tag.length():
		var code:=run_tag.unicode_at(i)
		if not ((code>=48 and code<=57) or (code>=65 and code<=90) or (code>=97 and code<=122) or code in [45,95]):
			push_error("Turn QA run tag requires letters, digits, hyphen or underscore");quit(2);return
	base=Layout.walk_height(365,1380)
	world=Node3D.new();root.add_child(world)
	var terrain:=StaticBody3D.new();terrain.collision_layer=1
	var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new()
	var a:=Vector3(356,0,1366);a.y=height(a);var b:=Vector3(378,0,1366);b.y=height(b)
	var c:=Vector3(356,0,1392);c.y=height(c);var d:=Vector3(378,0,1392);d.y=height(d)
	shape.set_faces(PackedVector3Array([a,b,c,b,d,c]));collision.shape=shape;terrain.add_child(collision);world.add_child(terrain)
	var observer:=Node3D.new();observer.position=Vector3(372,base+1.5,1383);world.add_child(observer)
	route=ClearRoute.new();route.player=observer;world.add_child(route)
	validator=Fauna.new();state=validator.default_state()
	var row:Dictionary=state.goats[TEST_INDEX]
	row.position=ground(Vector3(365,0,1380));row.goal=row.position;row.state="rest";row.until=300.0
	goat=Goat.new();goat.manager=route;goat.record=row;goat.position=row.position;goat.rotation.y=float(row.yaw);route.animal=goat;world.add_child(goat)
	prepare_sole_markers();await frames(25)
	check("actual imported skin and unchanged capsule settle before the turn",goat.skeleton.get_bone_count()==15 and goat.is_on_floor() and goat.collision_layer==4 and goat.collision_mask==(1|4|16) and bool(goat.gait_diagnostics().contacts))
	var first:Dictionary=goat.gait_diagnostics();contact_cursor=route.contacts.size()
	previous=goat.global_position;first_yaw=goat.rotation.y
	row.state="walk";row.arrived=false;row.goal=ground(goat.global_position+Vector3(2.4,0,-3.1))
	var first_goal:Vector3=row.goal
	measuring=true
	await measure("opposing_initial_heading",34)
	row.goal=ground(goat.global_position+Vector3(-1.7,0,-3.4));row.arrived=false
	var second_goal:Vector3=row.goal
	await measure("ordinary_goal_turn",30)
	measuring=false
	var last:Dictionary=goat.gait_diagnostics();var counters:Dictionary={}
	for key in ["rays","solves","pose_calls","contact_resets","rejected_landings","touchdowns","solve_usec"]:counters[key]=int(last.get(key,0))-int(first.get(key,0))
	check("actual process cadence is fixed15 simulation",process_deltas.size()>=SAMPLE_FRAMES-1 and process_deltas.all(func(delta:float):return absf(delta-1.0/15.0)<.0001),{"count":process_deltas.size(),"first":process_deltas[0] if not process_deltas.is_empty() else -1.0})
	check("ordinary native motion executes the disclosed substantial turn",stayed_physical and travelled>2.8 and max_step<.14 and max_yaw_change>1.2 and maximum_observer<16.0,{"travel_m":travelled,"maximum_render_step_m":max_step,"maximum_yaw_change_rad":max_yaw_change,"observer_min_m":minimum_observer,"observer_max_m":maximum_observer})
	check("turning feet retain the existing finite reach bound",finite and max_reach<.14,{"maximum_target_error_m":max_reach,"limit_m":.14})
	check("planted turning feet retain the existing XZ contact bound",supported_stance_samples>40 and max_stance_xz<.055,{"supported_stance_samples":supported_stance_samples,"maximum_stance_error_xz_m":max_stance_xz,"limit_m":.055})
	check("actual bearing soles retain support without penetration",minimum_bearing_feet>=1 and min_sole_clearance>=-.018,{"minimum_bearing_feet":minimum_bearing_feet,"minimum_bearing_clearance_m":min_sole_clearance,"contact_gap_limit_m":.035})
	var bad_callbacks:Array=callback_checks.filter(func(item):return not item.passed)
	check("each real hoof callback matches the evaluated supported sole",callback_checks.size()>=8 and callback_checks.size()==int(counters.touchdowns) and bad_callbacks.is_empty(),{"callbacks":callback_checks.size(),"touchdowns":counters.touchdowns,"invalid_callbacks":bad_callbacks})
	check("ordinary turns preserve contact locks without global resets",int(counters.contact_resets)==0,counters)
	check("turn pose and support query costs remain bounded",int(counters.pose_calls)>0 and int(counters.pose_calls)<=SAMPLE_FRAMES and int(counters.rays)<=int(counters.pose_calls)*12,counters)
	check("turn animation preserves four identities and exact v1 fields",contract_kept and validator.valid_state(state) and state.version==1 and state.goats.size()==4)
	var failed:int=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var path:="res://build/fauna-quality-turn"+("-"+run_tag if not run_tag.is_empty() else "")+".json"
	var output:=FileAccess.open(path,FileAccess.WRITE)
	output.store_string(JSON.stringify(json_value({"failed":failed,"checks":checks,"first":first,"last":last,"counter_deltas":counters,"callbacks":callback_checks,"observations":observations,"engine":Engine.get_version_info(),"process_deltas":process_deltas,"physics_ticks_per_second":Engine.physics_ticks_per_second,
		"fixture":{"physical_id":"pasture_03","initial_yaw_rad":first_yaw,"plane_slope":Vector3(SLOPE.x,0,SLOPE.y),"first_goal":first_goal,"second_goal":second_goal,"observer":observer.position,"sole_measurement":"16 authored bottom-ring vertices per rigid lower-bone hoof, transformed through actual imported Skeleton3D poses"},
		"scope":"One actual imported goat03/native capsule on a disclosed sloped collision plane; two explicit destinations through a clear-route adapter; ordinary physics and native _process animation. Fixed15 logic/contact regression, no rendering/device FPS or subjective audio claim. No direct animate/contact calls; original four-ID/v1 state retained."}),"  "));output.close()
	world.queue_free();validator.free();await frames(12)
	print("OROM_FAUNA_QUALITY_TURN_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
