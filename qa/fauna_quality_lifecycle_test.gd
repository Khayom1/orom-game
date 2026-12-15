extends SceneTree
## Native capsule/imported skin lifecycle fixtures. A real narrow center pad
## keeps the capsule supported while the surrounding hoof-support plane is
## removed; no CharacterBody collision, motion or physics callback is disabled.
## ClearRoute supplies only a clear goal and an actual observer position.
const Goat=preload("res://game/rural_goat.gd")
const Fauna=preload("res://game/rural_fauna.gd")
const Layout=preload("res://game/rural_layout.gd")
const SOLES=[Vector3(-.185,.003,-.413),Vector3(-.185,.003,.407),Vector3(.185,.003,-.413),Vector3(.185,.003,.407)]

class ClearRoute:
	extends Node3D
	var stream:Node3D
	var player:Node3D
	var contacts:=0
	var contact_events:Array[Dictionary]=[]
	func steer(_goat:CharacterBody3D,desired:Vector3) -> Vector3:return desired
	func observer_distance(at:Vector3) -> float:
		return Vector2(at.x-player.global_position.x,at.z-player.global_position.z).length()
	func hoof_contact(id:String,at:Vector3,speed:float) -> void:
		contacts+=1
		contact_events.append({"id":id,"position":at,"speed":speed,"physics_frame":Engine.get_physics_frames()})

var world:Node3D
var route:ClearRoute
var goat:CharacterBody3D
var observer:Node3D
var ground_body:StaticBody3D
var validator:Node3D
var state:Dictionary
var base:=0.0
var slope:=Vector2(.14,-.16)
var checks:Array=[]
var samples:Array=[]

func _initialize() -> void:_run.call_deferred()

func check(label:String,passed:bool,detail:Variant="") -> void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))

func frames(count:int) -> void:
	for i in count:
		await process_frame
		await create_timer(0.0).timeout

func height(at:Vector3) -> float:
	return base+(at.x-365.0)*slope.x+(at.z-1380.0)*slope.y

func make_ground(hole:=Vector3.INF,half_size:=.075) -> StaticBody3D:
	var result:=StaticBody3D.new();result.collision_layer=1
	var collision:=CollisionShape3D.new();var shape:=ConcavePolygonShape3D.new()
	var vertices:=PackedVector3Array()
	# Retriangulate the same planar support around an exact small missing
	# patch. Only the center rectangle is absent; no other support is removed.
	var xs:Array[float]=[354.0,377.0]
	var zs:Array[float]=[1368.0,1392.0]
	if hole.is_finite():
		xs=[354.0,hole.x-half_size,hole.x+half_size,377.0]
		zs=[1368.0,hole.z-half_size,hole.z+half_size,1392.0]
	for x in range(xs.size()-1):
		for z in range(zs.size()-1):
			if hole.is_finite() and x==1 and z==1:continue
			var a:=Vector3(xs[x],0,zs[z]);a.y=height(a)
			var b:=Vector3(xs[x+1],0,zs[z]);b.y=height(b)
			var c:=Vector3(xs[x],0,zs[z+1]);c.y=height(c)
			var d:=Vector3(xs[x+1],0,zs[z+1]);d.y=height(d)
			vertices.append_array(PackedVector3Array([a,b,c,b,d,c]))
	shape.set_faces(vertices);collision.shape=shape;result.add_child(collision);world.add_child(result)
	return result

func center_pad() -> void:
	var pad:=StaticBody3D.new();pad.name="DisclosedCentralCapsuleSupport";pad.collision_layer=1
	pad.position=Vector3(365,base-.10,1380)
	var collision:=CollisionShape3D.new();var shape:=BoxShape3D.new()
	shape.size=Vector3(.16,.20,.16);collision.shape=shape;pad.add_child(collision);world.add_child(pad)

func contract() -> Dictionary:
	var row:Dictionary=goat.record;var keys:Array=row.keys();keys.sort()
	var durable:Dictionary={}
	for key in ["id","index","goal","state","hunger","thirst","fatigue","phase","until"]:durable[key]=row[key]
	return {"keys":keys,"durable":durable,"other_rows":[state.goats[1].duplicate(true),state.goats[2].duplicate(true),state.goats[3].duplicate(true)]}

func feet_snapshot(label:String) -> Dictionary:
	var feet:Array=goat.foot_positions()
	var finite:=feet.size()==4
	var all_supported:=feet.size()==4
	var max_anchor_height:=0.0;var max_anchor_distance:=0.0;var max_reach_error:=0.0
	var max_stance_error:=0.0;var min_normal_dot:=1.0
	var expected_normal:=Vector3(-slope.x,1.0,-slope.y).normalized()
	for i in feet.size():
		var foot:Dictionary=feet[i]
		for key in ["position","anchor","target","normal"]:finite=finite and (foot[key] as Vector3).is_finite()
		all_supported=all_supported and bool(foot.supported)
		var nominal:Vector3=goat.global_transform*SOLES[i]
		max_anchor_height=maxf(max_anchor_height,absf(foot.anchor.y-height(foot.anchor)))
		max_anchor_distance=maxf(max_anchor_distance,Vector2(foot.anchor.x-nominal.x,foot.anchor.z-nominal.z).length())
		max_reach_error=maxf(max_reach_error,(foot.position as Vector3).distance_to(foot.target))
		min_normal_dot=minf(min_normal_dot,(foot.normal as Vector3).dot(expected_normal))
		if foot.stance:max_stance_error=maxf(max_stance_error,Vector2(foot.position.x-foot.anchor.x,foot.position.z-foot.anchor.z).length())
	var result:={"label":label,"finite":finite,"supported":all_supported,"contacts":bool(goat.gait_diagnostics().contacts),
		"max_anchor_height_error_m":max_anchor_height,"max_anchor_distance_from_current_sole_xz_m":max_anchor_distance,
		"max_reach_error_m":max_reach_error,"max_stance_error_xz_m":max_stance_error,"minimum_normal_dot":min_normal_dot,
		"body":goat.global_position,"feet":feet,"gait":goat.gait_diagnostics()}
	samples.append(result);return result

func reacquire(label:String) -> Dictionary:
	for i in 36:
		await frames(1)
		if bool(goat.gait_diagnostics().contacts):return feet_snapshot(label)
	return feet_snapshot(label+"-timeout")

func support_at(at:Vector3) -> Dictionary:
	var ray:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.55,at-Vector3.UP*.70,1)
	return world.get_world_3d().direct_space_state.intersect_ray(ray)

func inside_patch(at:Vector3,center:Vector3) -> bool:
	return absf(at.x-center.x)<.075 and absf(at.z-center.z)<.075

func missing_landing_case() -> void:
	# Finish the preceding real movement, then let the ordinary gait initiate
	# another walk. Reading the planned foot target does not command a step.
	goat.record.goal=goat.global_position;goat.record.state="rest"
	await frames(75)
	var goal:Vector3=goat.global_position+Vector3(0,0,-2.4);goal.y=height(goal)
	goat.record.goal=goal;goat.record.state="walk";goat.record.arrived=false
	var durable:=var_to_bytes(contract())
	var selected:Dictionary={}
	var gait:RefCounted=goat.get("_gait")
	for i in 100:
		await frames(1)
		for foot:Dictionary in gait.feet:
			if str(foot.key).begins_with("front_") and bool(foot.swing) and float(foot.swing_t)>.001 and float(foot.swing_t)<.40 and Vector2(goat.velocity.x,goat.velocity.z).length()>.70:
				var planned:Vector3=foot.end
				var nominal:Vector3=goat.global_transform*Vector3(foot.rest.x,.003,foot.rest.z)
				if Vector2(planned.x-nominal.x,planned.z-nominal.z).length()>.34:
					selected={"key":foot.key,"planned":planned,"swing_t":foot.swing_t};break
		if not selected.is_empty():break
	check("regression observes a naturally planned supported front-foot swing",not selected.is_empty() and not support_at(selected.get("planned",Vector3.ZERO)).is_empty(),selected)
	if selected.is_empty():return
	var hole:Vector3=selected.planned
	var event_start:=route.contact_events.size()
	var rejected_before:=int(goat.gait_diagnostics().get("rejected_landings",0))
	ground_body.queue_free();ground_body=make_ground(hole)
	await frames(2)
	var nominal_support:=true
	for sole:Vector3 in SOLES:nominal_support=nominal_support and not support_at(goat.global_transform*sole).is_empty()
	check("only the planned landing loses support while capsule and nominal feet remain supported",support_at(hole).is_empty() and goat.is_on_floor() and nominal_support,{"hole":hole,"half_size_m":.075,"body":goat.global_position})
	var rejected:=false
	for i in 40:
		await frames(1)
		if int(goat.gait_diagnostics().get("rejected_landings",0))>rejected_before:rejected=true;break
	var planted_in_hole:=false
	for foot:Dictionary in goat.foot_positions():
		if str(foot.key)==str(selected.key):planted_in_hole=bool(foot.stance) and inside_patch(foot.anchor,hole)
	var bad_events:=0;var events:Array=[]
	for i in range(event_start,route.contact_events.size()):
		var event:Dictionary=route.contact_events[i];events.append(event.duplicate(true))
		if inside_patch(event.position,hole):bad_events+=1
	var result:={"label":"landing-support-removed-during-real-swing","selected":selected,"rejected":rejected,
		"planted_in_hole":planted_in_hole,"unsupported_hook_events":bad_events,"hook_events":events,"gait":goat.gait_diagnostics()}
	samples.append(result)
	check("missing landing is rejected without planting or a hoof-contact event",rejected and not planted_in_hole and bad_events==0 and support_at(hole).is_empty(),result)
	# Restore that physical patch and require later ordinary touchdowns. This
	# makes suppression distinguishable from disabling the hook or animation.
	ground_body.queue_free();ground_body=make_ground()
	var contacts_before:=route.contacts
	await frames(55)
	check("restored support permits later genuine hoof-contact hooks",route.contacts>contacts_before and goat.is_on_floor() and bool(goat.gait_diagnostics().contacts),{"before":contacts_before,"after":route.contacts})
	check("landing rejection preserves native collision and the durable state contract",goat.collision_layer==4 and goat.collision_mask==(1|4|16) and var_to_bytes(contract())==durable and validator.valid_state(state))

func _run() -> void:
	Engine.max_fps=0
	base=Layout.walk_height(365,1380)
	world=Node3D.new();root.add_child(world);ground_body=make_ground();center_pad()
	observer=Node3D.new();observer.position=Vector3(368,base+1.0,1380);world.add_child(observer)
	route=ClearRoute.new();route.player=observer;world.add_child(route)
	validator=Fauna.new();state=validator.default_state()
	var row:Dictionary=state.goats[0]
	row.position=Vector3(365,base+.018,1380);row.goal=row.position;row.state="rest";row.until=300.0;row.yaw=0.0
	goat=Goat.new();goat.manager=route;goat.record=row;goat.position=row.position;world.add_child(goat)
	await frames(65)
	check("fixture retains imported 15-bone skin and original native capsule",goat.skeleton!=null and goat.skeleton.get_bone_count()==15 and goat.collision_layer==4 and goat.collision_mask==(1|4|16) and goat.is_physics_processing() and goat.is_on_floor())
	var before_contract:=var_to_bytes(contract())
	var initial:Dictionary=feet_snapshot("initial-supported-slope")
	check("all four initial foot locks are supported",initial.contacts and initial.supported and initial.finite and initial.max_anchor_height_error_m<.025,initial)
	var supported_position:Vector3=goat.global_position
	ground_body.queue_free();await frames(16)
	var absent:Dictionary=feet_snapshot("hoof-support-removed")
	check("missing hoof support invalidates previously live contact locks",not absent.contacts and not absent.supported and absent.finite,absent)
	check("support-loss fixture keeps the real capsule on its disclosed center pad",goat.is_on_floor() and goat.global_position.distance_to(supported_position)<.05 and goat.collision_mask==(1|4|16),goat.global_position)
	check("contact loss does not alter save identity, needs, goal or schema",var_to_bytes(contract())==before_contract)
	# The replacement plane has the opposite cross-slope. A restored cached
	# anchor would be visibly above/below this actual new surface.
	slope=Vector2(-.14,.16);ground_body=make_ground()
	var renewed:Dictionary=await reacquire("first-contact-on-rebuilt-slope")
	check("first reacquired locks use the new collision plane",renewed.contacts and renewed.supported and renewed.finite and renewed.max_anchor_height_error_m<.025 and renewed.minimum_normal_dot>.98,renewed)
	await frames(55)
	var settled:Dictionary=feet_snapshot("settled-rebuilt-slope")
	check("reacquired rig has finite bounded reach and stance error",settled.finite and settled.max_reach_error_m<.10 and settled.max_stance_error_xz_m<.035,settled)
	check("support restoration preserves the existing four-row v1 state",validator.valid_state(state) and var_to_bytes(contract())==before_contract and state.version==1 and state.goats.size()==4)
	# The observer is really 73 m to the side of the route; movement along Z
	# stays inside the production 70 m hide / 76 m unload interval. The fixture
	# keeps this already materialized body; manager loading is covered elsewhere.
	observer.global_position=goat.global_position+Vector3(73,0,0)
	var goal:Vector3=goat.global_position+Vector3(0,0,-3.4);goal.y=height(goal)
	row.goal=goal;row.state="walk";row.arrived=false
	var walking_contract:=var_to_bytes(contract())
	await frames(12)
	var hidden_start:Vector3=goat.global_position
	var hidden_rays:int=goat.gait_diagnostics().rays
	var peak_step:=0.0;var previous:=hidden_start
	for i in 150:
		await frames(1)
		peak_step=maxf(peak_step,previous.distance_to(goat.global_position));previous=goat.global_position
	var distance:float=route.observer_distance(goat.global_position)
	check("hidden materialized capsule actually travels within 70 to 76 metres",not goat.visible and distance>70 and distance<76 and goat.global_position.distance_to(hidden_start)>1.5 and goat.is_on_floor() and peak_step<.07,{"observer_distance_m":distance,"travel_m":goat.global_position.distance_to(hidden_start),"largest_step_m":peak_step})
	check("hidden interval adds no gait support queries",int(goat.gait_diagnostics().rays)==hidden_rays,{"before":hidden_rays,"after":goat.gait_diagnostics().rays})
	observer.global_position=goat.global_position+Vector3(3,0,0)
	var visible:Dictionary=await reacquire("first-visible-contact-after-hidden-travel")
	check("visibility return anchors feet near the current body",goat.visible and visible.contacts and visible.supported and visible.finite and visible.max_anchor_distance_from_current_sole_xz_m<.65 and visible.max_reach_error_m<.10,visible)
	check("visible resume keeps native motion and durable record contract",goat.collision_layer==4 and goat.collision_mask==(1|4|16) and var_to_bytes(contract())==walking_contract and validator.valid_state(state))
	await missing_landing_case()
	var failed:int=checks.filter(func(item):return not item.passed).size()
	DirAccess.make_dir_recursive_absolute("res://build")
	var report:=FileAccess.open("res://build/fauna-quality-lifecycle.json",FileAccess.WRITE)
	report.store_string(JSON.stringify({"failed":failed,"checks":checks,"samples":samples,"engine":Engine.get_version_info(),
		"scope":"Native Goat capsule and imported skin. Explicit center-pad/rebuilt-plane and removed-landing-patch fixtures, clear-route adapter and actual observer distance. Observes production swings and hoof hooks without invoking touchdown methods. This tests contact/visibility lifecycle, not manager loading, rendered quality or device FPS."},"  "));report.close()
	world.queue_free();validator.free();await frames(12)
	print("OROM_FAUNA_QUALITY_LIFECYCLE_OK checks=",checks.size()," failures=",failed)
	quit(0 if failed==0 else 1)
