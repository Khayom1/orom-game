extends "res://qa/code38_solo_continue_world.gd"
const BMW_ID:="panj_bmw_m5_cs"
func ticks(n:int)->void:
	for i in n:await physics_frame
func run()->void:
	var args:=OS.get_cmdline_user_args()
	var write:= "--write-recovery" in args
	var bad_car:= "--bad-car" in args
	var bad_foot:= "--bad-foot" in args
	var bad_route:= "--bad-route" in args
	if int(bad_car)+int(bad_foot)+int(bad_route)!=1:quit(2);return
	root.size=Vector2i(1280,720)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	for i in 120:
		await process_frame
		if is_instance_valid(current_scene):break
	var game:=current_scene
	if not is_instance_valid(game):quit(2);return
	if write:
		if Checkpoint.valid_save():quit(2);return
		game.menu.solo_start=&"panj";game._solo()
		check(await wait_ready(game),"native Panj mounts before making test checkpoint")
		if not is_instance_valid(game.session):end();return
		await ticks(8)
		game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		var state:=Checkpoint.read_save()
		check(not state.is_empty() and state.district=="panj","actual player checkpoint written")
		if state.is_empty():end();return
		if bad_route:
			var corridor:Node3D=game.session.world.corridor
			var edge:=Vector3.INF
			for station:float in [2100.,2600.,3100.,3700.,4300.,4900.]:
				var center:Vector3=corridor.point_at(station)
				var ahead:Vector3=corridor.point_at(station+4.)
				var tangent:Vector3=(ahead-center).slide(Vector3.UP).normalized()
				for side:float in [-1.,1.]:
					var point:=center+tangent.cross(Vector3.UP)*side*43.
					point.y=float(game.session.world.visit_floor_at(point.x,point.z))+.10
					var dist:float=corridor.nearest(Vector2(point.x,point.z)).z
					if dist>39. and dist<49. and not game.session.world.valid_visit_position(point):edge=point;break
				if edge.is_finite():break
			check(edge.is_finite(),"real mapped 39m corridor boundary fixture found")
			if not edge.is_finite():end();return
			state.foot=Checkpoint.values(edge)
		elif bad_foot:
			state.foot[1]-=1.0
		else:
			var at:=Checkpoint.vector(state.foot)+Vector3(3.,0.,0.)
			state.cars=[{"id":BMW_ID,"at":Checkpoint.values(at),"origin":Checkpoint.values(at+Vector3.UP*.5),"basis":[[1.,0.,0.],[0.,-1.,0.],[0.,0.,-1.]],"yaw":0.,"linear":[0.,0.,0.],"angular":[0.,0.,0.],"beam":2,"condition":"","interior":true,"gear":1,"engine":true}]
			state.occupied=BMW_ID;state.seat=0
		check(Checkpoint.save(state)==OK and not Checkpoint.read_save().is_empty(),"unsafe world state intentionally remains a schema-valid readable envelope")
		end();return
	var prior:=Checkpoint.read_save()
	var bytes:=FileAccess.get_file_as_bytes(Checkpoint.PATH)
	check(not prior.is_empty(),"separate process reads unsafe but valid prior checkpoint")
	var button:=game.menu.find_child("ContinueButton",true,false) as Button
	check(is_instance_valid(button) and not button.disabled,"title Continue enabled for readable snapshot")
	if not is_instance_valid(button):end();return
	button.pressed.emit()
	for i in 120:
		if game._loading:break
		await process_frame
	var opened:=await wait_ready(game)
	check(opened,"same prior snapshot reaches native world")
	if not is_instance_valid(game.session):end();return
	var s:CanvasLayer=game.session
	check(s.solo_resume_recovered and s.visitor.enabled and not s.fleet.aboard and not s._spawn_input_locked and s.solo_start_supported(),"recovered only on current safe support and normal player controls")
	check(s._resume_foot_clear(s.visitor.global_position),"current native standing capsule and exit clearance pass")
	if bad_car:
		var row:Dictionary=s.pending_solo_car(BMW_ID)
		check(not row.is_empty() and row.beam==2 and row.basis==prior.cars[0].basis,"unsafe owned BMW row retained, not spawned or lost")
	else:
		check(s.visitor.global_position.distance_to(Checkpoint.vector(prior.foot))<35.,"local safe relocation, never remote teleport")
	var archived:=false
	for name:String in DirAccess.get_files_at("user://solo-archives"):
		if FileAccess.get_file_as_bytes("user://solo-archives/".path_join(name))==bytes:archived=true
	check(archived,"original checkpoint preserved byte-for-byte before new write")
	var next:=Checkpoint.read_save()
	check(not next.is_empty() and next.occupied=="" and next.cars.size()==prior.cars.size(),"current recovered save keeps car count and records on-foot state")
	end()
