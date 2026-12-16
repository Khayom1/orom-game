extends SceneTree
## Ordinary Main scenario with one initial player placement. Keep the same
## actors, walker, nav/physics, seating, climate and social controllers.
const Main=preload("res://game/main.tscn")
const Climate=preload("res://game/climate.gd")
const Routine=preload("res://game/rural_household_schedule.gd")
const ADULTS:=["bog_said","bog_zebo"]
const START:=Vector3(-230.0,34.07,777.55)
var game:Node3D
var life:Node3D
var resident:Dictionary={}
var steps:Dictionary={}
var travel:Dictionary={}
var prior:Dictionary={}
var max_stride:=0.0
var passed:=0
var failed:=0

func _initialize()->void:
	run.call_deferred()

func check(label:String,ok:bool,detail:Variant="")->bool:
	if ok:passed+=1
	else:failed+=1
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
	return ok

func frames(n:int)->void:
	for i in n:await physics_frame

func set_hour(total:float)->void:
	game.climate.elapsed_seconds=(total-Climate.START_HOUR)*Climate.SECONDS_PER_HOUR
	game._update_climate(0.0)

func wait_for(condition:Callable,seconds:float,track:=false)->bool:
	var stop:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<stop:
		await physics_frame
		if track:
			for id:String in ADULTS:
				var at:Vector3=resident[id].global_position
				var previous:Vector3=prior.get(id,at)
				var span:=Vector2(previous.x,previous.z).distance_to(Vector2(at.x,at.z))
				if span>.004:
					steps[id]=int(steps.get(id,0))+1
					travel[id]=float(travel.get(id,0.0))+span
				max_stride=maxf(max_stride,span)
				prior[id]=at
		if condition.call():return true
	return false

func both_activity(activity:String,seat_suffix:String)->bool:
	for id:String in ADULTS:
		var person:Node3D=resident[id]
		if person.daily_activity!=activity or not person.arrived or not str(person.goal_id).contains(seat_suffix):
			return false
		if seat_suffix!="_garden" and not person.seated:return false
	return true

func same_place_record(person:Node3D,actor_id:String)->bool:
	var row:Dictionary=life.records[actor_id]
	return life.owns(person) and person.actor_id==actor_id and person.home_id==row.home \
		and person.assigned_bed==row.bed and person.household_id==row.family

func sees_both()->bool:
	var camera:Camera3D=game.player.camera
	var midpoint:Vector3=(resident[ADULTS[0]].global_position+resident[ADULTS[1]].global_position)*.5
	var heading:=midpoint+Vector3.UP*.90-camera.global_position
	game.player.yaw=atan2(-heading.x,-heading.z)
	game.player.pitch=atan2(heading.y,Vector2(heading.x,heading.z).length())
	await frames(42)
	for id:String in ADULTS:
		var character:Node3D=resident[id]
		var target:Vector3=character.global_position+Vector3.UP*1.06
		var query:=PhysicsRayQueryParameters3D.create(camera.global_position,target,1|16,[game.player.get_rid()])
		var hit:=camera.get_world_3d().direct_space_state.intersect_ray(query)
		if character.avatar==null or not character.avatar.is_visible_in_tree() or not camera.is_position_in_frustum(target) or not hit.is_empty():
			return false
	return true

func policy_fixtures()->void:
	var a:Dictionary=life.records.bog_said.duplicate()
	var b:Dictionary=life.records.bog_zebo.duplicate()
	var other:Dictionary=life.records.bog_aziz
	var wanted:=[Routine.preferred_seat(a,"family_time",12.25,false),Routine.preferred_seat(b,"family_time",12.25,false)]
	check("only the bound pair can select their distinct existing midday seats",wanted==["bog_home_02_porch_a","bog_home_02_porch_b"]
		and Routine.preferred_seat(other,"family_time",12.25,false).is_empty())
	a.home="bog_home_01"
	check("other household, rain, morning and urgent needs cannot force the porch",
		Routine.preferred_seat(a,"family_time",12.25,false).is_empty()
		and Routine.preferred_seat(b,"family_time",12.25,true).is_empty()
		and Routine.preferred_seat(b,"family_time",8.2,false).is_empty()
		and Routine.preferred_seat(b,"meal",12.25,false).is_empty()
		and Routine.preferred_seat(b,"family_time",13.4,false).is_empty())
	a.home="bog_home_02";a.activity="family_time";a.goal=wanted[0];a.seated=true
	b.activity="family_time";b.goal=wanted[1];b.seated=true
	var both_valid:=Routine.pair_on_porch(a,b,12.25,false)
	b.seated=false
	check("logical social contact requires two different occupied household seats",
		both_valid and not Routine.pair_on_porch(a,b,12.25,false) and not Routine.pair_on_porch(a,a,12.25,false))

func run()->void:
	root.size=Vector2i(1280,720)
	Engine.max_fps=0
	game=Main.instantiate();game.inspection=true;root.add_child(game)
	game.frame_sampling_active=false
	life=game.rural_life
	game.player.enabled=false;game.player.set_physics_process(false)
	game.player.first_person=true;game.player.position=START;game.player.reset_motion()
	set_hour(57.2) # dry day 2, 09:12: real climate sample, no forced NPC action.
	game._update_rural_observers()
	policy_fixtures()
	var ready:=await wait_for(func():
		return (game.world_stream.is_area_ready(START,14) and life.near_sites.has("bogiston")
			and life.near_sites.bogiston.nav_ready and life.near_sites.bogiston.startup_pending.is_empty()),30)
	if not check("normal streaming created a single native Bogiston simulation",ready):
		await finish();return
	var site:Node3D=life.near_sites.bogiston
	for person in site.humans:
		if person.actor_id in ADULTS:resident[person.actor_id]=person
	if not check("same pair and normal six locally simulated residents",
			resident.size()==2 and life.records.size()==12 and life.humans.size()==6
			and same_place_record(resident[ADULTS[0]],ADULTS[0]) and same_place_record(resident[ADULTS[1]],ADULTS[1])):
		await finish();return
	game.player.enabled=true;game.player.set_physics_process(true)
	var garden:=await wait_for(func():return both_activity("garden","_garden"),24,true)
	check("the same adults walk to and reach their actual garden goals first",garden,
		[resident[ADULTS[0]].goal_id,resident[ADULTS[1]].goal_id])
	var talks_before:=int(life.families.bog_family_02.conversations)
	steps.clear();travel.clear();prior.clear()
	set_hour(60.17) # normal dry day-2 weather at 12:10, same player and actor poses
	var porch:=await wait_for(func():return both_activity("family_time","_porch"),55,true)
	check("live noon schedule brings both physical adults onto their own seats",porch
		and resident.bog_said.goal_id=="bog_home_02_porch_a" and resident.bog_zebo.goal_id=="bog_home_02_porch_b",
		{"goals":[resident.bog_said.goal_id,resident.bog_zebo.goal_id],"steps":steps,"travel_m":travel})
	if porch:
		check("both walk continuously from garden to porch, not teleported",
			float(travel.get("bog_said",0.0))>2.0 and float(travel.get("bog_zebo",0.0))>2.0 and max_stride<.28,max_stride)
		check("both seated actors are visible to the actual nearby game camera",await sees_both())
		var social:=await wait_for(func():return int(life.families.bog_family_02.conversations)>talks_before,9)
		check("the normal social clock records contact and head/gaze, not forced dialogue",
			social and resident.bog_said.social_look_until>0.0 and resident.bog_zebo.social_look_until>0.0)
	var snapshot:Dictionary=life.save_state()
	check("existing v1 save contract still accepts exactly twelve identities and known goals",
		snapshot.version==1 and snapshot.records.size()==12 and life._validate_saved(snapshot))
	set_hour(108.70) # day 4, 12:42 near crest of real cyclic front
	var paused:=await wait_for(func():return both_activity("shelter","_sofa"),36,true)
	check("real rain interrupts porch routine and moves both adults to existing indoor seats",
		game.climate.conditions.rain>.08 and paused,[resident.bog_said.goal_id,resident.bog_zebo.goal_id])
	await finish()

func finish()->void:
	game.queue_free()
	await frames(4)
	print("OROM_HOUSEHOLD_ROUTINE_"+("OK" if failed==0 else "FAIL")+" "+str({"passed":passed,"failed":failed}))
	quit(0 if failed==0 else 1)
