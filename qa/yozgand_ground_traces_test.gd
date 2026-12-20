extends "res://qa/yozgand_soil_contact_test.gd"
## Stock Solo HUD + native CharacterBody, chassis and map, including mixed tire support.
var fx:Node3D
func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock Solo title mounts district"):await finish();return
	actor=s.visitor;sound=s.district_sound;fx=s.world.get_node_or_null("SoloGroundTraces")
	if not check(is_instance_valid(fx) and fx.get_child_count()==2,"only two instanced batches installed on stock Solo"):await finish();return
	check(fx.sole_batch.multimesh.instance_count==48 and fx.dust_batch.multimesh.instance_count==24,"hard GPU batch ceilings (48 + 24)")
	check(fx.find_children("*","CollisionObject3D",true,false).is_empty(),"effect layer adds no physics objects")
	check(fx.sole_batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and fx.dust_batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"no new shadow draws")
	check(fx.ground==sound._world_contact and fx.total_prints==0 and fx.total_puffs==0,"mute-independent shared support map; no cold-start artifacts")
	sound.set_enabled(false)
	var film:Dictionary
	for rec:Dictionary in s.world.get_node("DocumentedWaterPoints").placements:
		if rec.wetness>.5:film=rec
	var p:=Vector2(film.coordinates[1][0],film.coordinates[1][1])
	var q:=Vector2(film.coordinates[2][0],film.coordinates[2][1])
	var along:=(q-p).normalized();var perp:=Vector2(along.y,-along.x)
	var start:=p.lerp(q,.27)
	var damp:=await pass_on_foot(start,along)
	var dm:Dictionary=fx.prints.back().duplicate() if not fx.prints.is_empty() else {}
	if not check(not dm.is_empty() and dm.damp>.3 and not damp.lost_floor,"native gait leaves a damp Chorsu footprint with audio disabled"):await finish();return
	var count:int=fx.total_prints
	var dry:=await pass_on_foot(start+perp*2.2,along)
	var dp:Dictionary=fx.prints.back().duplicate() if not fx.prints.is_empty() else {}
	check(not dp.is_empty() and dp.damp<.08 and float(dp.opacity)<float(dm.opacity) and not dry.lost_floor and fx.total_prints>count,"separate native dry gait is visibly subtler than damp")
	check(fx.prints.size()>=2 and fx.prints[-1].side==-fx.prints[-2].side,"left/right impressions alternate")
	check(fx.sole_batch.multimesh.visible_instance_count==fx.prints.size() and dp.tr.basis.x.length()>.10 and dp.tr.basis.z.length()>.25,"instances carry shoe-sized world transforms")
	count=fx.total_prints;await ticks(24)
	check(fx.total_prints==count,"standing creates no prints")
	var transforms_before:int=fx._print_transform_writes
	var age_before:float=fx.prints.back().age
	await ticks(70)
	var dry_elapsed:float=fx.prints.back().age-age_before
	check(fx._print_transform_writes==transforms_before and dry_elapsed>.8,
		"steady real prints age without repeating stored transforms")
	s.world.set_district_weather(.88,.84)
	age_before=fx.prints.back().age
	await ticks(65)
	check(fx.prints.back().age-age_before>dry_elapsed*2.,
		"existing uncovered footprint erodes faster during the district shower")
	var dry_path:=start+perp*2.2
	await pass_on_foot(dry_path,along)
	var new_stamp:Dictionary=fx.prints.back().duplicate() if not fx.prints.is_empty() else {}
	check(not new_stamp.is_empty() and new_stamp.damp>.5 and float(new_stamp.opacity)>float(dp.opacity)
		and sound.damp_ground_weight(new_stamp.point)<.08,
		"fresh earth print darkens from district wetness without changing native hydrology")
	s.world.set_district_weather(0.,0.)
	count=fx.total_prints
	var a:=Vector2(-194.05,438.36);var b:=Vector2(-212.54,341.54);var lane:=(b-a).normalized()
	await pass_on_foot((a+b)*.5,lane)
	check(fx.total_prints==count and fx.prints.is_empty(),"actual paved-street walk leaves no earth prints; long relocation clears previous trail")
	await extra_foot_negatives(p,q,along)
	var fleet:Node=s.fleet
	var car:RigidBody3D=fleet.cars[0]
	var door:Vector3=fleet.door_position(car,0)
	door.y=s.world.visit_floor_at(door.x,door.z)+.055
	s.world.set_visit_focus(door);actor.reset_motion();actor.global_position=door;actor.last_safe_position=door
	await ticks(15)
	c._activate(&"context");await ticks(22)
	if not check(fleet.is_driver() and car==fleet.current,"occupied stock vehicle via ordinary HUD/context"):await finish();return
	count=fx.total_prints
	check(fx.total_puffs==0,"idling parked car has no dust")
	c.keyboard_keys[KEY_W]=true
	await ticks(125)
	c.keyboard_keys.erase(KEY_W)
	var captured:Array=fx.puffs.duplicate(true)
	if not check(fx.total_puffs>=3 and not captured.is_empty(),"driver throttle on actual packed dirt produces visible dust"):await finish();return
	check(fx.total_prints==count and fx.dust_batch.multimesh.visible_instance_count>0,"seating never stamps phantom footsteps")
	# The driven front wheels can cross the first gravel verge before the rear
	# clears the dirt bay. Assert actual support per wheel, not a uniform yard.
	var allowed:=captured.all(func(d:Dictionary)->bool:
		return d.point.is_finite() and d.normal.y>.60 and d.material in ["packed_dirt","gravel"] and str(fx.ground.tire_surface_at(d.point))==d.material and fx.ground.damp_ground_weight(d.point)<=.08)
	check(allowed and captured.any(func(d:Dictionary):return d.material=="packed_dirt"),"actual wheel points match their individual dry ground (including dirt bay)")
	print("TRACE bay samples=",captured.map(func(d:Dictionary):return [d.wheel,d.material,str(fx.ground.tire_surface_at(d.point)),d.normal.y]))
	print("TRACE dirt samples=",fx.total_puffs," last=",captured[-1].point," damp print=",dm.opacity," dry print=",dp.opacity)
	c.keyboard_keys[KEY_SPACE]=true;await ticks(160);c.keyboard_keys.erase(KEY_SPACE)
	var parked:int=fx.total_puffs
	await ticks(65)
	check(fx.total_puffs==parked and fx.puffs.is_empty() and fx.dust_batch.multimesh.visible_instance_count==0,"braked dust fades to zero without further emissions")
	# Reposition the same occupied car between test sites, not a fabricated tire;
	# throttle and contact remain the production solver and district HUD.
	var reverse_before:int=fx.total_puffs
	c._activate(&"reverse");c.keyboard_keys[KEY_W]=true;await ticks(139)
	c.keyboard_keys.erase(KEY_W)
	check(car.get_longitudinal_speed_mps()<-.8 and fx.total_puffs>reverse_before,"real reverse gear emits at tire contacts behind a reversing car")
	c._activate(&"reverse")
	var split:=(a+b)*.5+Vector2(-lane.y,lane.x)*3.60
	await drive_patch(car,split,lane,145)
	var mixed:Array=fx.puffs.duplicate(true)
	check(not mixed.is_empty() and mixed.all(func(v:Dictionary)->bool:return v.material=="gravel" and str(fx.ground.tire_surface_at(v.point))=="gravel"),"real mixed pavement/gravel gives dust only on gravel")
	var wheels:Array=car.get_telemetry().get("wheels",[])
	var ids:Array=wheels.map(func(w:Dictionary):return w.surface_id)
	check("dry_asphalt" in ids and "gravel" in ids and mixed.size()<=24,"simultaneous real split tire supports and bounded dust")
	print("TRACE split tires=",ids," active puffs=",mixed.size())
	await drive_patch(car,(a+b)*.5,lane,115)
	check(fx.puffs.is_empty(),"same powered car on clean road generates no soil cloud")
	await drive_patch(car,p.lerp(q,.48)+Vector2(-along.y,along.x)*float(car.get_vehicle_spec().track.x)*.5,along,100)
	var humid:Array=fx.puffs.duplicate(true)
	check(not humid.is_empty() and humid.all(func(v:Dictionary)->bool:return fx.ground.damp_ground_weight(v.point)<=.08 and fx.ground.tire_surface_at(v.point)==&"packed_dirt"),"moving mixed dry/damp support emits only from dry tires")
	# Keep the same dry-ground solver points and change only district weather.
	var dry_road := (a+b)*.5+Vector2(-lane.y,lane.x)*3.60
	parked=fx.total_puffs
	s.world.set_district_weather(.88,.84)
	await drive_patch(car,dry_road,lane,145)
	check(car.linear_velocity.length()>.80 and fx.total_puffs==parked and fx.puffs.is_empty(),
		"automatic-weather intensity suppresses dust while a real vehicle moves")
	s.world.set_district_weather(0.,.58)
	await drive_patch(car,dry_road,lane,145)
	check(car.linear_velocity.length()>.80 and fx.total_puffs==parked,
		"no dust burst while the road is still drying")
	s.world.set_district_weather(0.,0.)
	await drive_patch(car,dry_road,lane,145)
	check(fx.total_puffs>parked,"dry pavement edge re-enables true gravel wheel dust")
	await wet_and_air_controls(car)
	var pause_count:int=fx.total_puffs
	s._show_options(true);await ticks(25);s._show_options(false)
	check(fx.total_puffs==pause_count,"menu prevents new contact effects")
	var ref:WeakRef=weakref(fx)
	await leave()
	check(ref.get_ref()==null,"return to title frees both local pools")
	print("GROUND_TRACES_NATIVE ",checks-failures,"/",checks)
	await finish()

func drive_patch(car:RigidBody3D,start:Vector2,along:Vector2,n:int)->void:
	c.keyboard_keys.erase(KEY_W);c.keyboard_keys[KEY_SPACE]=true
	var floor_pos:=bed(start)
	s.world.set_visit_focus(floor_pos)
	car.freeze=true
	car.global_transform=Transform3D(Basis.looking_at(Vector3(along.x,0,along.y),Vector3.UP),floor_pos+Vector3.UP*(car.get_spawn_origin_height_m()+.10))
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO;car.resume_after_recovery(car.global_position)
	await ticks(13)
	car.freeze=false;car.sleeping=false
	await ticks(38)
	c.keyboard_keys.erase(KEY_SPACE);c.keyboard_keys[KEY_W]=true
	await ticks(n)
	c.keyboard_keys.erase(KEY_W)

func stage_actor(at_pos:Vector3,dir:Vector2)->void:
	actor.reset_motion();actor.global_position=at_pos+Vector3.UP*.16
	actor.last_safe_position=actor.global_position;actor.yaw=atan2(dir.x,dir.y)
	s.world.set_visit_focus(at_pos);await ticks(38)

func extra_foot_negatives(a:Vector2,b:Vector2,along:Vector2)->void:
	var h:Node3D=s.world.family_layer.houses[121]
	var hall:Vector3=h.get_node("Anchors/Hall").global_position
	await stage_actor(hall,Vector2(1,0))
	var count:int=fx.total_prints;var indoor_moving:=false
	move(true)
	for i in 21:
		await physics_frame
		if actor.is_on_floor() and actor.velocity.length()>.6 and not fx.ground.shelter_material_at(actor.global_position).is_empty():indoor_moving=true
	move(false);await ticks(10)
	check(indoor_moving and fx.total_prints==count,"native movement in real house #121 does not imprint floorboards")
	await stage_actor(bed(a.lerp(b,.54)),along)
	move(true)
	var wet_frames:=0;var wet_stamps:=0;var air_stamps:=0
	for i in 105:
		var pre:int=fx.total_prints
		await physics_frame
		if actor.in_water:
			wet_frames+=1
			if fx.total_prints>pre:wet_stamps+=1
	move(false)
	check(wet_frames>10 and wet_stamps==0,"real ankle-deep Chorsu crossing leaves zero underwater prints")
	var dry_patch:=a.lerp(b,.27)+Vector2(along.y,-along.x)*2.2
	await stage_actor(bed(dry_patch),along)
	actor.request_jump();move(true)
	var air_frames:=0
	for i in 47:
		var pre:int=fx.total_prints
		await physics_frame
		if not actor.is_on_floor():
			air_frames+=1
			if fx.total_prints>pre:air_stamps+=1
	move(false)
	check(air_frames>4 and air_stamps==0,"native jump produces no midair shoe prints")

func wet_and_air_controls(car:RigidBody3D)->void:
	# A tiny independent solver control on the *same* map proves the opt-in
	# telemetry's rain rejection; the current district has no global rain switch.
	var chassis=preload("res://game/yozgand/fleet/runtime/chassis/road_chassis_3d.gd").new()
	chassis.configure("opel_astra_g");chassis.ground_trace_capture=true
	chassis.ground_surface_at=car.ground_surface_at
	var floor_rig:=StaticBody3D.new()
	floor_rig.position=car.global_position+Vector3(0.,8.,-3.)
	floor_rig.set_meta("road_surface","packed_dirt")
	var collider:=CollisionShape3D.new();var pad:=BoxShape3D.new();pad.size=Vector3(8.,.4,8.)
	collider.shape=pad;floor_rig.add_child(collider);s.world.add_child(floor_rig)
	chassis.position=floor_rig.position+Vector3.UP*(.20+chassis.get_spawn_origin_height_m()+.10)
	s.world.add_child(chassis)
	chassis.set_driver_inputs(0.,1.,1.,"packed_dirt",.85)
	await ticks(35)
	var sample:Dictionary=chassis.get_telemetry()
	var wet_ground:bool=sample.wheels.all(func(w):return w.grounded and w.surface_id=="packed_dirt")
	check(is_equal_approx(float(sample.wetness),.85) and wet_ground and chassis.ground_trace_wheels().is_empty(),"explicit wet chassis rejects dust even with four confirmed packed-dirt wheels")
	print("TRACE wetness=",sample.wetness," dry-label-supported=",wet_ground," dust-samples=",chassis.ground_trace_wheels().size())
	chassis.queue_free();floor_rig.queue_free()
	c.keyboard_keys[KEY_SPACE]=true;await ticks(160)
	var base:=car.global_position+Vector3.UP*5.
	car.global_position=base;car.linear_velocity=-car.global_basis.z*2.
	car.resume_after_recovery(base)
	await ticks(4)
	var n:int=fx.total_puffs
	var wheel_reports:Array=car.ground_trace_wheels()
	check(wheel_reports.size()==4 and wheel_reports.all(func(w):return not w.grounded),"real occupied car initially has four unsupported wheels")
	await ticks(10)
	check(fx.total_puffs==n and car.linear_velocity.length()>.8,"airborne moving car makes no new dust")
	c.keyboard_keys.erase(KEY_SPACE)
