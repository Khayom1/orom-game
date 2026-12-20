extends "res://qa/yozgand_solo_shallows_test.gd"
## No swim state, velocities or transforms are injected after a dry staging
## on approach. The title, map, walker, buoyancy and native support are stock.
var basin:Node3D
var swim_contacts:Array[Vector3]=[]

func run()->void:
	if FileAccess.file_exists("user://district-start.cfg"):quit(2);return
	root.size=Vector2i(1280,720);change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await frames(5);game=current_scene
	if not check(await title_button("SoloButton") and await mount(),"touch stock Solo and enter real district"):await finish();return
	actor=s.visitor;drain=s.world.get_node("DocumentedWaterPoints")
	actor.stepped.connect(func(p:Vector3,kind:StringName,_power:float):
		if kind!=&"water":return
		if actor.swimming:swim_contacts.append(p)
		else:wet_steps.append(p)
	)
	basin=drain.get_node_or_null("SoloIrrigationBasin")
	if not check(is_instance_valid(basin) and basin.get_meta("origin")==&"fictional_game_irrigation_structure","only authored explicitly fictional playable basin"):await finish();return
	check(basin.find_children("*","CollisionObject3D",true,false).size()==1 and basin.liner.get_child_count()==1 and basin.water_mesh.get_child_count()==0 and drain.shallow_surface_at(basin.center.x,basin.center.y)==-INF,"one real liner body, water mesh is not a collider or the old shallows")
	check(basin.min_centerline_m>=20. and basin.water_mesh.mesh.get_faces().size()==6 and basin.liner.get_child(0).shape.get_faces().size()<=180,"well off route centerline, two exact water triangles, small native liner")
	print("BASIN_SITE corridor_station_m=",basin.STATION," min_centerline_m=",basin.min_centerline_m," liner_triangles=",basin.liner.get_child(0).shape.get_faces().size()/3," fictional=true")
	var roadway:Vector3=s.world.corridor.point_at(basin.STATION)
	var near_outer:Vector2=basin._world(0.,3.)
	var west:Array=drain.placements[1].coordinates
	check(not is_finite(actor.water_surface_at(roadway.x,roadway.z)) and not is_finite(actor.water_surface_at(near_outer.x,near_outer.y)) and not is_finite(actor.water_surface_at(west[0][0],west[0][1])) and not is_finite(actor.water_surface_at(NAN,0.)),"world outside, road, dry drainage and NaN have no water")
	var approach:Vector2=basin._world(-22.,-23.6)
	await place(floor_at(approach),basin.across)
	var centre:Vector2=basin.center
	var q:=PhysicsRayQueryParameters3D.create(Vector3(centre.x,basin.level+2.,centre.y),Vector3(centre.x,basin.floor_y-.2,centre.y),1,[actor.get_rid()])
	var hit:=actor.get_world_3d().direct_space_state.intersect_ray(q)
	var floor_match:bool=not hit.is_empty() and hit.collider==basin.liner and absf(hit.position.y-actor.water_bed_height.call(centre.x,centre.y))<=.006
	check(floor_match and absf(actor.water_surface_at(centre.x,centre.y)-hit.position.y-1.80)<.006,"native ray hits physical liner exactly 1.8m below matching water surface")
	var art_faces:PackedVector3Array=basin.water_mesh.mesh.get_faces()
	var exact:=true
	for i in range(0,art_faces.size(),3):
		var p:Vector3=(art_faces[i]+art_faces[i+1]+art_faces[i+2])/3.
		exact=exact and absf(actor.water_surface_at(p.x,p.z)-p.y)<=.004
	check(exact,"renderer plane and geographic query match inside the finite footprint")
	# Approach from the route-facing side on actual outdoor terrain, not from
	# inside a staged basin. Stop short of the ramp and turn through yaw.
	var start:Vector3=actor.global_position
	walk(true)
	for i in 930:
		await physics_frame
		var diff:=actor.global_position-start
		if Vector2(diff.x,diff.z).dot(basin.across)>=23.5:break
	walk(false);await ticks(32)
	var lat:Vector2=basin._station(Vector2(actor.global_position.x,actor.global_position.z))
	var entry:Vector3=s.world.corridor.nearest(approach)
	check(entry.is_finite() and entry.z<4.0 and absf(lat.y)<.40 and actor.is_on_floor() and not actor.in_water,
		"normal controls reach dry ramp from the existing road edge without staging closer")
	print("BASIN_APPROACH road_offset=",entry.z," ramp_station=",lat.x," bank_offset=",lat.y)
	var leg1:=await traverse(basin.along)
	print("BASIN_TRAVERSE forward=",leg1)
	check(leg1.completed and leg1.wade_before and leg1.swim_frames>40 and leg1.wade_after and leg1.dry_exit,"dry→wade→swim→wade→walk at opposite bank via native locomotion")
	check(leg1.distance_m>40. and leg1.depth_m>=1.70 and leg1.entries==1 and leg1.exits==1 and leg1.max_step_m<.15 and leg1.unsupported_frames>30,"actual floating traversal, no teleport or repeated threshold flicker")
	var leg2:=await traverse(-basin.along)
	print("BASIN_TRAVERSE return=",leg2)
	check(leg2.completed and leg2.wade_before and leg2.swim_frames>40 and leg2.dry_exit and leg2.entries==1 and leg2.exits==1,"same native body re-enters on return and safely exits first bank")
	# The same stock event signals submerged steps AND authored swimming hand
	# strokes. A stroke carries its world point on the surface, not below it.
	var authored_rig:bool=is_instance_valid(actor.avatar.skeleton)
	var stroke_points_match:=swim_contacts.all(func(p:Vector3)->bool:return absf(actor.water_surface_at(p.x,p.z)-p.y)<.004)
	print("BASIN_WATER_CONTACTS flooded_steps=",wet_steps.size()," surface_hand_strokes=",swim_contacts.size()," authored_rig=",authored_rig)
	check(wet_steps.size()>=2 and wet_steps.all(func(p:Vector3)->bool:return actor.water_surface_at(p.x,p.z)>p.y+.08)
		and stroke_points_match and (not authored_rig or not swim_contacts.is_empty()),"flooded footsteps and native hand strokes each use the actual water at their own contact heights")
	var old_hydro:Dictionary=s.world.hydro_count
	check(old_hydro.colliders_added==0 and old_hydro.shallow_triangles<=24,"original sourced Chorsu strip still has unchanged surface and no collider")
	print("SOLO_IRRIGATION_BASIN ",checks-failures,"/",checks)
	await finish()

func traverse(dir:Vector2)->Dictionary:
	actor.yaw=atan2(dir.x,dir.y)
	var initial:Vector3=actor.global_position
	var previous:=initial;var ticks_run:=0;var swim_frames:=0;var unsupported:=0
	var wade_before:=false;var wade_after:=false;var done:=false
	var max_step:=0.;var depth:=0.;var stalled:=0;var stop_contact:=""
	var en:int=actor.swim_motion.entries;var ex:int=actor.swim_motion.exits
	walk(true)
	for i in 2350:
		await physics_frame
		ticks_run+=1
		var q:=actor.global_position
		var step:=q.distance_to(previous)
		max_step=maxf(max_step,step);previous=q
		stalled=stalled+1 if step<.0001 else 0
		if stalled>100:
			if actor.get_slide_collision_count()>0:
				var last:=actor.get_slide_collision(0)
				stop_contact=str(last.get_collider())+" normal="+str(last.get_normal())
			break
		depth=maxf(depth,actor.swim_motion.depth)
		if actor.swimming:
			swim_frames+=1
			if not actor.is_on_floor():unsupported+=1
		elif actor.in_water:
			if swim_frames>0:wade_after=true
			elif actor.is_on_floor():wade_before=true
		var p:Vector2=basin._station(Vector2(q.x,q.z))
		if absf(p.x)>22. and swim_frames>0 and p.x*dir.dot(basin.along)>0.:
			done=true
			break
	walk(false);await ticks(20)
	return {"completed":done,"wade_before":wade_before,"wade_after":wade_after,
		"distance_m":Vector2(previous.x-initial.x,previous.z-initial.z).length(),"max_step_m":max_step,"depth_m":depth,
		"swim_frames":swim_frames,"unsupported_frames":unsupported,"ticks":ticks_run,"entries":actor.swim_motion.entries-en,
		"exits":actor.swim_motion.exits-ex,"final_world":previous,"final_local":basin._station(Vector2(previous.x,previous.z)),"contact":stop_contact,"dry_exit":actor.is_on_floor() and not actor.in_water and not actor.swimming}
