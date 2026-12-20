extends "res://qa/yozgand_solo_shallows_test.gd"
## Native title/map/input/physics. Tests stage the same stock player and driver
## near representative legs; this is not a claim to have driven all 7.2 km.
const Contact=preload("res://game/yozgand/world_contact.gd")
const OldPlan=preload("res://game/rural_layout.gd")
var context:Contact.Context
var route:Node3D
var panj:Node3D
var world:Node3D

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"stock title tap to active Solo district"):await finish();return
	actor=s.visitor;world=s.world;route=world.corridor;panj=world.panj
	context=Contact.for_world(world)
	drain=world.get_node("DocumentedWaterPoints")
	actor.stepped.connect(func(p:Vector3,kind:StringName,_power:float):if kind==&"water":wet_steps.append(p))
	await chorsu()
	var car:RigidBody3D=s.fleet.cars[0]
	var door:Vector3=s.fleet.door_position(car,0)
	await place(door,Vector2(0.,1.))
	c._activate(&"context");await ticks(22)
	if not check(s.fleet.is_driver() and s.fleet.current==car,"board existing parked stock car via normal controls"):await finish();return
	# Run with the already orthogonal real driver, not a scripted chassis probe.
	var start:=car.global_position
	var bay:=await drive_for(car,135)
	check(bay.travel_m>=1.5 and bay.fully_loaded>=70 and "packed_dirt" in bay.surfaces,"Yozgand dry earthen bay has real powered movement and support")
	report("Yozgand earthen bay",bay)
	check(start.distance_to(car.global_position)>1.5 and context.damp_ground_weight(start)<=.08,"bay travel genuinely moved on a dry ground sample")
	# The audited RB08 sign is at 464.137 m and the joining road is at 506.137 m.
	var rb:Dictionary=await drive_route(car,486.,155)
	check(rb.travel_m>=2. and rb.fully_loaded>=85 and "gravel" in rb.surfaces,"RB08 junction approach follows its existing residential-gravel road")
	report("RB08 approach, station 486 m",rb)
	var seam_s:float=route.station[route.cell_ranges[18].y]
	var mid:Dictionary=await drive_route(car,seam_s-2.4,164)
	check(mid.travel_m>=4. and mid.fully_loaded>=100 and "dry_asphalt" in mid.surfaces,"real solver remains supported across streamed corridor cell boundary")
	check(mid.end_station>seam_s and mid.floor_drop_m<.65,"car actually crosses the named stream seam without falling")
	report("streamed station %.2f m seam"%seam_s,mid)
	var edge:Dictionary=await drive_route(car,route.length_m-4.8,166)
	check(edge.travel_m>=5. and edge.fully_loaded>=92 and edge.local_z<-.32,"wheels travel from corridor onto Panj native pad")
	report("Panj boundary (end minus 4.8 m)",edge)
	# Known new asphalt core outside the older bypass centerline footprint.
	fan_boundary_sweep()
	var repaired:Vector3=panj.to_global(Vector3(9.35,0.,-11.))
	var baseline:=original_panj_profile(repaired)
	var active_solo:bool=panj.solo_arrival_contact_enabled
	panj.solo_arrival_contact_enabled=false
	var unopted:=Contact.Context.new(world)
	check(active_solo and panj.arrival_asphalt_at(repaired) and baseline!=&"paving" and unopted.outdoor_material_at(repaired)==baseline and unopted.tire_surface_at(repaired)!=&"dry_asphalt","unopted (LAN/legacy) contact context keeps original feet and tires despite the same rendered approach")
	panj.solo_arrival_contact_enabled=active_solo
	var outer:Vector3=panj.to_global(Vector3(17.,0.,-11.))
	var raised:=repaired+Vector3.UP*1.0
	check(is_instance_valid(panj.get_node_or_null("ArrivalPaving")) and panj.arrival_asphalt_at(repaired) and context.material_at(repaired)==&"paving" and context.tire_surface_at(repaired)==&"dry_asphalt","Panj east approach: actual paved core now drives both soles and tires")
	check(not panj.arrival_asphalt_at(outer) and context.tire_surface_at(outer)!=&"dry_asphalt" and not panj.arrival_asphalt_at(raised),"same pad's grass/shoulder and point above road are not classified as new asphalt")
	var tangent:=Vector3(.45,0.,-1.).rotated(Vector3.UP,panj.global_rotation.y).normalized()
	await stage_car(car,panj.to_global(Vector3(10.,0.,-9.1)),tangent)
	var fan:Dictionary=await drive_for(car,96)
	check(fan.travel_m>=1.5 and fan.fully_loaded>=56 and "dry_asphalt" in fan.surfaces and fan.pad_support>=56,"actual powered wheels use shared approach profile supported by the existing civic pad")
	report("Panj east approach",fan)
	print("SOLO_TERRAIN_LINKS ",checks-failures,"/",checks)
	await finish()

func chorsu()->void:
	var film:Dictionary={}
	for rec:Dictionary in drain.placements:
		if rec.wetness>.5:film=rec
	if not check(not film.is_empty(),"authored finite Chorsu reach present"):return
	var a:=Vector2(film.coordinates[1][0],film.coordinates[1][1])
	var b:=Vector2(film.coordinates[2][0],film.coordinates[2][1])
	var dir:=(b-a).normalized()
	var bank:=Vector2(dir.y,-dir.x)
	var damp_pt:=floor_at(a.lerp(b,.27))
	var dry_pt:=floor_at(a.lerp(b,.27)+bank*2.2)
	check(context.damp_ground_weight(damp_pt)>=.8 and context.tire_surface_at(damp_pt)==&"damp_packed_dirt" and context.damp_ground_weight(dry_pt)==0. and context.tire_surface_at(dry_pt)==&"packed_dirt","actual reachable Chorsu damp and dry bank give distinct shared wheel/sole support")
	var row:=await input_traverse(a.lerp(b,.54),dir,4.9)
	check(row.started_dry and row.end_dry and row.wade_frames>45 and row.changes==2 and row.always_supported and not row.went_swimming,"ordinary walk enters and exits exact Chorsu shallows while grounded")
	check(row.step_splashes>=1 and wet_steps.all(func(p:Vector3)->bool:return actor.water_surface_at(p.x,p.z)>p.y+.08) and not is_finite(actor.water_surface_at(dry_pt.x,dry_pt.z)),"step effects only in authored foot-deep water, never the dry bank")
	print("TERRAIN_WADE ",row)

# Exact pre-P3 WorldContact Panj outdoor branch from pinned 7323bb7.
func original_panj_profile(at:Vector3)->StringName:
	var q:Vector3=panj.to_local(at)+panj.LEGACY_ARRIVAL
	var p:=Vector2(q.x,q.z)
	for lane in OldPlan.CHASHMASOR_STREETS:
		for i in range(lane.points.size()-1):
			var a:Vector3=lane.points[i];var b:Vector3=lane.points[i+1]
			if Geometry2D.get_closest_point_to_segment(p,Vector2(a.x,a.z),Vector2(b.x,b.z)).distance_to(p)<float(lane.width)+.1:return &"paving"
	for path in OldPlan.CHASHMASOR_WALKS:
		if Geometry2D.get_closest_point_to_segment(p,path[0],path[1]).distance_to(p)<1.15:return &"paving"
	if Vector2(q.x-280.,q.z-1572.).length()<4.15:return &"paving"
	return &"grass" if p.y>1540. and absf(p.x-280.)<28. else &"earth"

func fan_boundary_sweep()->void:
	var changed:=0;var checked:=0;var false_positive:=0
	var median_same:=true;var roof_same:=true
	for y:float in [0.,.36,2.2]:
		for z_index in range(-3,53):
			var z:=float(z_index)*.5
			for x_index in range(-42,43):
				var x:=float(x_index)*.5
				var at:Vector3=panj.to_global(Vector3(x,y,-z))
				if not panj.contains_position(at):continue
				var before:=original_panj_profile(at)
				var after:=context.outdoor_material_at(at)
				checked+=1
				if after!=before:
					changed+=1
					if y>0. or z<3.9 or z>19. or absf(x)<1.8 or not panj.arrival_asphalt_at(at) or after!=&"paving":false_positive+=1
				if z>7. and absf(x)<4.:median_same=median_same and before==after
				if y>0.:roof_same=roof_same and before==after
	check(checked>12000 and changed>3 and false_positive==0,"reference sweep: all changed cells are supported-height asphalt core; other profiles are exact baseline")
	check(median_same and roof_same and not panj.arrival_asphalt_at(Vector3(NAN,0.,0.)) and context.outdoor_material_at(Vector3(NAN,0.,0.))==&"earth","median, elevated samples and invalid coordinates unchanged")
	var interiors:=0
	var stable:=true
	for building in panj.art.values():
		var at:Vector3=building.global_position
		at.y=building.floor_height_at(at)
		if not at.is_finite():continue
		var interior:=context.shelter_material_at(at)
		if interior.is_empty():continue
		interiors+=1
		stable=stable and context.material_at(at)==interior and not panj.arrival_asphalt_at(at)
	check(interiors>0 and stable,"authored civic room support still overrides outdoor approach material")
	print("TERRAIN_FAN_REFERENCE samples=",checked," corrected=",changed," outside=",false_positive," interior=",interiors)

func drive_route(car:RigidBody3D,station:float,ticks_n:int)->Dictionary:
	var start:Vector3=route.point_at(station)
	var forward:Vector3=(route.point_at(station+.6)-route.point_at(station-.6)).slide(Vector3.UP).normalized()
	await stage_car(car,start,forward)
	var result:=await drive_for(car,ticks_n)
	var end:=car.global_position
	result.end_station=route.nearest(Vector2(end.x,end.z)).x
	result.local_z=panj.to_local(end).z
	return result

func stage_car(car:RigidBody3D,where:Vector3,forward:Vector3)->void:
	c.keyboard_keys[KEY_SPACE]=true
	c.keyboard_keys.erase(KEY_W)
	world.set_visit_focus(where)
	car.freeze=true
	var floor_y:float=world.visit_floor_at(where.x,where.z)
	car.global_transform=Transform3D(Basis.looking_at(forward,Vector3.UP),Vector3(where.x,floor_y+car.get_spawn_origin_height_m()+.105,where.z))
	car.linear_velocity=Vector3.ZERO;car.angular_velocity=Vector3.ZERO
	car.resume_after_recovery(car.global_position)
	await ticks(20)
	car.freeze=false;car.sleeping=false
	await ticks(39)
	c.keyboard_keys.erase(KEY_SPACE)

func drive_for(car:RigidBody3D,frames_n:int)->Dictionary:
	var origin:=car.global_position
	var loaded:=0;var max_drop:=0.;var pad:=0
	var mats:Dictionary={}
	c.keyboard_keys[KEY_W]=true
	for i in frames_n:
		await physics_frame
		var at:=car.global_position
		var floor_distance:float=world.visit_floor_at(at.x,at.z)-at.y
		max_drop=maxf(max_drop,floor_distance)
		var rows:Array=car.ground_trace_wheels()
		var full:=0;var supports_pad:=0
		for w:Dictionary in rows:
			if w.grounded and w.has("support_at") and w.support_at.is_finite():
				full+=1
				mats[w.surface_id]=true
				var support:Object=instance_from_id(w.support_object_id)
				if is_instance_valid(support) and support.name==&"PadSupport":supports_pad+=1
		if full==4:loaded+=1
		if supports_pad>=3:pad+=1
	c.keyboard_keys.erase(KEY_W)
	var move:Vector3=car.global_position-origin
	return {"travel_m":move.slide(Vector3.UP).length(),"fully_loaded":loaded,"samples":frames_n,"floor_drop_m":max_drop,"surfaces":mats.keys(),"pad_support":pad}

func report(leg:String,result:Dictionary)->void:
	print("TERRAIN_LEG ",leg," ",result)
