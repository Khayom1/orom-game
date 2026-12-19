extends "res://qa/yozgand_sidearm_touch_test.gd"
## Stock district, native solver/input. Teleports only stage the samples;
## no movement, slowdown, stopping distance or water state is injected.
var actor:CharacterBody3D
var sound:Node
func ticks(n:int)->void:
	for i in n:await physics_frame

func move(down:bool)->void:
	var key:=InputEventKey.new()
	key.keycode=KEY_S;key.physical_keycode=KEY_S;key.pressed=down
	Input.parse_input_event(key);Input.flush_buffered_events()

func bed(p:Vector2)->Vector3:
	return Vector3(p.x,s.world.visit_floor_at(p.x,p.y),p.y)

func pass_on_foot(start:Vector2,along:Vector2)->Dictionary:
	var pos:=bed(start)
	s.world.set_visit_focus(pos)
	await ticks(5)
	actor.reset_motion();actor.global_position=pos+Vector3.UP*.25
	actor.last_safe_position=actor.global_position;actor.yaw=atan2(along.x,along.y)
	await ticks(35)
	var weight:float=sound.damp_ground_weight(actor.global_position)
	var kind:StringName=sound.material_at(actor.global_position)
	var contacts:=0;var submerged:=false;var empty_floor:=false
	move(true)
	await ticks(7)
	var speed:=Vector2(actor.velocity.x,actor.velocity.z).length()
	for i in 40:
		await ticks(1)
		if float(sound.damp_ground_weight(actor.global_position))>.55:contacts+=1
		submerged=submerged or actor.in_water or actor.swimming
		empty_floor=empty_floor or not actor.is_on_floor()
	move(false)
	var released:=actor.global_position
	var top:=Vector2(actor.velocity.x,actor.velocity.z).length()
	await ticks(30)
	var delta:=actor.global_position-released
	return {"start_weight":weight,"soil":kind,"initial_mps":speed,"release_mps":top,
		"stop_m":Vector2(delta.x,delta.z).length(),"contacts":contacts,"swam":submerged,
		"lost_floor":empty_floor,"stopped":Vector2(actor.velocity.x,actor.velocity.z).length()<.01}

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"touch Solo and load real district"):await finish();return
	actor=s.visitor;sound=s.district_sound
	if not check(actor.district_ground_motion and actor.footing_damp_at.is_valid(),"actual Solo contact sampler bound"):await finish();return
	var drain:Node=s.world.get_node("DocumentedWaterPoints")
	var data:Array=drain.placements
	if not check(data.size()==2 and int(s.world.hydro_count.colliders_added)==0,"both authored reaches and zero new collision bodies"):await finish();return
	var film:Dictionary={};var dry:Dictionary={}
	for record:Dictionary in data:
		if record.wetness>.5:film=record
		else:dry=record
	if not check(not film.is_empty() and not dry.is_empty(),"distinct wet and dry authored geometry"):await finish();return
	var p:Vector2=Vector2(film.coordinates[1][0],film.coordinates[1][1])
	var q:Vector2=Vector2(film.coordinates[2][0],film.coordinates[2][1])
	var along:=(q-p).normalized()
	var sideways:=Vector2(along.y,-along.x)
	var start:=p.lerp(q,.27)
	var damp:=await pass_on_foot(start,along)
	var clean:=await pass_on_foot(start+sideways*2.2,along)
	print("SOIL_CONTACT native damp=",damp," clean=",clean)
	check(damp.start_weight>.80 and damp.soil==&"damp_earth" and clean.start_weight==0. and clean.soil==&"earth","actual supported feet distinguish damp center/adjacent unpaved soil")
	check(damp.contacts>=30 and clean.contacts==0 and not damp.swam and not clean.swam and not damp.lost_floor and not clean.lost_floor,"feet remain grounded throughout, not wading/swimming")
	check(damp.initial_mps<clean.initial_mps*.88 and damp.initial_mps>clean.initial_mps*.64,"damp contact changes real acceleration, not just material label")
	check(absf(damp.release_mps-clean.release_mps)<.05 and damp.stop_m>clean.stop_m*1.15 and damp.stopped and clean.stopped,"same-speed release brakes farther on damp earth without uncontrolled sliding")
	var lane:Vector3=s.world.corridor.point_at(4288.)
	check(sound.damp_ground_weight(lane)==0. and sound.material_at(lane)==&"paving","adjacent active road is still dry paving")
	# This long visual field strip begins outside the playable corridor.
	# Stage the negative control on its actual accessible eastern segment.
	var tip:=Vector2(dry.coordinates[-1][0],dry.coordinates[-1][1])
	var inner:=Vector2(dry.coordinates[-2][0],dry.coordinates[-2][1])
	var dry_center:=tip.lerp(inner,.25)
	check(s.world.valid_visit_position(bed(dry_center)),"dry control is in playable corridor")
	var other:=await pass_on_foot(dry_center,(tip-inner).normalized())
	print("SOIL_CONTACT dry_field=",other)
	check(other.contacts==0 and other.start_weight==0. and not other.swam and not other.lost_floor,"native west dry field reach stays ordinary supported terrain")
	check(sound.damp_ground_weight(bed(start)+Vector3.UP*1.)==0.,"overhead point is not wet from X/Z alone")
	var wet_body:=drain.get_node("ChorsuDitchReach")
	check(wet_body is MeshInstance3D and wet_body.get_child_count()==0 and not is_finite(actor.water_surface_at(start.x,start.y)),"original moisture-test stretch remains damp-only with no new collider")
	print("SOIL_CONTACT ",checks-failures,"/",checks)
	await finish()
