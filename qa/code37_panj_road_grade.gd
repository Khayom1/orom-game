extends SceneTree
## Stock Solo entry; no substitute physics sphere, fake heights or mock world.
func _initialize()->void: run.call_deferred()
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 8:await physics_frame
	var game:=current_scene
	var solo:=game.find_child("SoloButton",true,false) as Button
	if not is_instance_valid(solo):push_error("No real start menu");quit(1);return
	solo.pressed.emit()
	for i in 2400:
		await physics_frame
		if is_instance_valid(game.session) and game.mount_stage=="ready" and not game._loading and is_instance_valid(game.session.world.panj_quarter.access):break
	if not is_instance_valid(game.session) or not is_instance_valid(game.session.world.panj_quarter.access):push_error("No live road deck");quit(1);return
	var world:Node3D=game.session.world
	var panj:Node3D=world.panj
	var data:Dictionary=preload("res://game/yozgand/panj-quarter.json").data
	var rows:Array=preload("res://game/yozgand/panj_access_decks.gd").district_roads(data.game_access)
	var bad:=0;var samples:=0;var max_grade:=0.;var max_gap:=0.;var seam_max:=0.;var before:=0.
	var space:=world.get_world_3d().direct_space_state
	var road_count:=0
	for row:Dictionary in rows:
		if row.get("junction_fill",false):road_count+=1
		for i in range(1,row.points.size()):
			var from:=Vector2(row.points[i-1][0],row.points[i-1][1]); var to:=Vector2(row.points[i][0],row.points[i][1])
			var tangent:=from.direction_to(to); var side:=Vector2(-tangent.y,tangent.x)
			var steps:=maxi(1,ceili(from.distance_to(to)/.25))
			for offset:float in [-1.9,0.,1.9]:
				var previous:=NAN
				for k in steps+1:
					var p:=from.lerp(to,float(k)/steps)+side*offset
					var y:float=world.visit_floor_at(p.x,p.y)
					if not is_finite(y):bad+=1;continue
					if is_finite(previous):max_grade=maxf(max_grade,absf(y-previous)*steps/from.distance_to(to))
					previous=y
					var pos:=Vector3(p.x,y,p.y)
					var query:=PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.12,pos-Vector3.UP*.14,1)
					query.hit_back_faces=true
					var hit:=space.intersect_ray(query)
					if hit.is_empty():bad+=1
					else:max_gap=maxf(max_gap,absf(float(hit.position.y)-y))
					samples+=1
	for boundary in 3:
		for i in 300:
			var x:=0.;var z:=0.;var direction:=Vector2.ZERO
			if boundary==2:x=lerpf(-68.,68.,i/299.);z=-118.;direction=Vector2(0.,-.001)
			else:
				x=69. if boundary==0 else -69.;z=lerpf(-117.,-5.,i/299.)
				direction=Vector2(signf(x)*.001,0.)
			var inner:=panj.to_global(Vector3(x-direction.x,0.,z-direction.y));var outer:=panj.to_global(Vector3(x+direction.x,0.,z+direction.y))
			var h:float=world.corridor.base_height(Vector2(outer.x,outer.z))
			var y:float=panj.height_at(inner.x,inner.z)
			if not is_finite(y):bad+=1;continue
			seam_max=maxf(seam_max,absf(h-y))
			before=maxf(before,absf(h-(panj.approach_origin.y+panj.arrival_surface_min)))
	print("PANJ37 edges=%f before=%f maxroadgrade=%f physicsgap=%f samples=%d bad=%d linked=%d" % [seam_max,before,max_grade,max_gap,samples,bad,road_count])
	quit(0 if road_count==4 and samples>3000 and max_grade<.16 and seam_max<.05 and bad==0 and max_gap<.12 else 1)
