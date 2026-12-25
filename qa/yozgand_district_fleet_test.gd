extends SceneTree
var count:=0
var failed:=0
func _initialize()->void:run.call_deferred()
func ok(passed:bool,what:String)->void:
	count+=1
	if not passed:
		failed+=1
		printerr("DISTRICT_FLEET_FAIL ",what)
func ticks(n:int)->void:
	for _i in n:await physics_frame
func run()->void:
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await process_frame
	await process_frame
	var solo := current_scene.find_child("SoloButton",true,false) as Button
	if solo==null:
		printerr("District title did not offer solo play")
		quit(2)
		return
	solo.pressed.emit()
	await process_frame
	await process_frame
	var s:CanvasLayer
	for _i in 1200:
		await physics_frame
		if not is_instance_valid(current_scene):break
		s=current_scene.get("session")
		if is_instance_valid(s) and is_instance_valid(s.fleet) and s.fleet.parking_ready and s.visit_controls.enabled:break
	if not is_instance_valid(s) or not is_instance_valid(s.fleet) or not s.fleet.parking_ready:
		printerr("DISTRICT_FLEET_FAIL actual district did not finish staged parking")
		if is_instance_valid(current_scene):current_scene.queue_free()
		await ticks(12)
		quit(2)
		return
	var f:Node3D=s.fleet
	# Exact approved 2012 S packs: independent paired optics, cabin trim and measured axles.
	ok(FileAccess.get_sha256("res://assets/yozgand_fleet/corolla_lod1.orom")=="34c4bb719db17018d82a84b7654b6f7950db7b15648bebfcf428292e235c11b9","photo-section Corolla S near asset pin")
	ok(FileAccess.get_sha256("res://assets/yozgand_fleet/corolla_lod2.orom")=="9d738d036a59576256c009a3e08b100695eda0f0f40d2f3b03c087983cc23b4b","photo-section Corolla S far asset pin")
	ok(f.parking_ready and f.cars.size()==4 and f.failures.is_empty(),"four mixed-fleet bodies: "+str(f.failures))
	var tallies:Dictionary={}
	var ids:Dictionary={}
	var actor: CharacterBody3D=s.visitor
	var spawn:Vector3=s.world.arrival_marker()
	var closest:=INF
	var farthest:=0.
	for car:RigidBody3D in f.cars:
		var range_m:=car.global_position.distance_to(spawn)
		closest=minf(closest,range_m);farthest=maxf(farthest,range_m)
		ids[car.instance_id]=true
		tallies[car.model_key]=int(tallies.get(car.model_key,0))+1
		ok(car.freeze and not car.is_processing() and car.get_node_or_null("FleetVisual")!=null,"parked, art visible, asleep "+car.instance_id)
		for hull:CollisionShape3D in car.find_children("*","CollisionShape3D",true,false):
			var q:=PhysicsShapeQueryParameters3D.new()
			q.shape=hull.shape;q.transform=hull.global_transform
			q.collision_mask=1|4|8|16;q.exclude=[car.get_rid()]
			ok(s.world.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty(),"hull is clear of scene and other cars "+car.instance_id)
	ok(ids.size()==4 and tallies=={"opel_astra_g":2,"toyota_corolla_s_2012":2}, "four distinct bodies: exactly two of each approved family")
	var cars:Array=f.cars
	if cars.size()!=4:quit(1);return
	var near_meshes:Dictionary={}
	var far_meshes:Dictionary={}
	for car:RigidBody3D in cars:
		var family:String=car.model_key
		var id:String=car.instance_id
		car.far_visual(true)
		var far:=primary_mesh(car._art.get("far",[]))
		ok(far!=null and (not far_meshes.has(family) or far_meshes[family]==far),"same-family shared distant geometry "+id)
		far_meshes[family]=far
		car.far_visual(false)
		var near:=primary_mesh(car._art.get("near",[]))
		ok(near!=null and near!=far and (not near_meshes.has(family) or near_meshes[family]==near),"same-family shared detailed geometry, distinct from far "+id)
		near_meshes[family]=near
		ok(car._art.rolls.size()==4 and car._art.rolls.all(func(n: Node3D)->bool:return n.get_child_count()>0),"four mounted visual wheels "+id)
	for car:RigidBody3D in cars:
		var id:String=car.instance_id
		# All four doors of each actual body must target that car and seat.
		for seat:int in [1,2,3,0]:
			var target:Vector3=f.door_position(car,seat)
			target.y=s.world.visit_floor_at(target.x,target.z)+.055
			actor.global_position=target
			actor.last_safe_position=target
			actor.velocity=Vector3.ZERO
			await ticks(6)
			ok(f.selected==car and f.selected_seat==seat and s.visit_controls.context_action==&"district_vehicle_enter","local door prompt %s:%d"%[id,seat])
			s.visit_controls._activate(&"context")
			await ticks(3)
			ok(f.aboard and f.current==car and f.seat_index==seat and f.is_driver()==(seat==0),"board correct car and seat %s:%d"%[id,seat])
			if not f.aboard or f.current!=car:break
			s.visit_controls._activate(&"lights")
			var beam:=car.get_node_or_null("DistrictBeamLeft") as SpotLight3D
			var right:=car.get_node_or_null("DistrictBeamRight") as SpotLight3D
			if seat!=0:
				ok(right==null or not right.visible,"passenger cannot enable right lamp "+id)
				ok(beam==null or not beam.visible,"passenger cannot switch on beams "+id)
			if seat==0:
				ok(right!=null and right.visible and not right.shadow_enabled and beam!=null and beam.visible and not beam.shadow_enabled and beam.spot_range>=18.,"driver HUD enables shadowless headlight "+id)
				if car.model_key=="toyota_corolla_s_2012":
					ok(corolla_glowing_emitters(car)==0,"approved shell stays free of unapproved optics "+id)
					ok(is_instance_valid(beam) and beam.spot_range==32.0 and beam.spot_angle==25.0 and beam.rotation.x<0.0,"Corolla uses a narrower down-aimed shadowless road beam "+id)
					car.far_visual(true)
					ok(is_instance_valid(beam) and beam.visible,"road illumination survives far LOD "+id)
					car.far_visual(false)
					ok(is_instance_valid(beam) and beam.visible,"road illumination survives near LOD "+id)
					for other:RigidBody3D in cars:
						if other!=car and other.model_key=="toyota_corolla_s_2012":
							ok(corolla_glowing_emitters(other)==0,"shared Corolla geometry keeps separate headlamp state")
				s.visit_controls._activate(&"lights")
				ok(beam!=null and right!=null and right.visible and beam.visible and beam.spot_range==76. and right.spot_range==76.,"second driver tap switches both beams to high "+id)
				s.visit_controls._activate(&"lights")
				ok(beam!=null and right!=null and not beam.visible and not right.visible,"third tap switches both beams off "+id)
				if car.model_key=="toyota_corolla_s_2012":
					ok(corolla_glowing_emitters(car)==0,"headlamp material restores on driver switch off "+id)
				s.visit_controls._activate(&"lights")
				if beam!=null:
					ok(beam.visible and car.to_local(beam.global_position).z<car.get_visual_datum_local_m().z-1.6 and beam.global_basis.z.dot(car.global_basis.z)>.98,"beam remounts at front, aims forward "+id)
				var start:Vector3=car.global_position
				var peak:=0.
				s.visit_controls.keyboard_keys[KEY_W]=true
				for _i in 110:
					await physics_frame
					peak=maxf(peak,car.linear_velocity.length())
				s.visit_controls.keyboard_keys.erase(KEY_W)
				s.visit_controls.keyboard_keys[KEY_SPACE]=true
				await ticks(120)
				s.visit_controls.keyboard_keys.erase(KEY_SPACE)
				ok(start.distance_to(car.global_position)>.35 and peak>.45 and car.linear_velocity.length()<peak*.55,"actual wheel torque, displacement and braking "+id)
			s.visit_controls._activate(&"exit_vehicle")
			await ticks(8)
			ok(not f.aboard and car.freeze and not s.visit_controls.vehicle_mode and actor.enabled,"grounded return to walker %s:%d"%[id,seat])
			if seat==0 and is_instance_valid(beam):ok(not beam.visible,"exiting driver retires beam "+id)
			if f.aboard:break
		if f.aboard:break
	ok(near_meshes.size()==2 and near_meshes.get("opel_astra_g")!=near_meshes.get("toyota_corolla_s_2012"),"two different near model resources")
	ok(far_meshes.size()==2 and far_meshes.get("opel_astra_g")!=far_meshes.get("toyota_corolla_s_2012"),"two different distant model resources")
	print("YOZGAND_DISTRICT_FLEET ",count-failed,"/",count," ",tallies," spawn ranges ",closest,"..",farthest)
	current_scene.queue_free()
	await process_frame
	await process_frame
	quit(1 if failed else 0)


func primary_mesh(pieces: Array)->Mesh:
	if pieces.is_empty():return null
	var anchor:Node3D=pieces[0]
	if anchor is MeshInstance3D:return (anchor as MeshInstance3D).mesh
	for piece:MeshInstance3D in anchor.find_children("*","MeshInstance3D",true,false):
		if piece.mesh!=null:return piece.mesh
	return null

func corolla_glowing_emitters(car: RigidBody3D) -> int:
	var total := 0
	for lens: MeshInstance3D in car.get_node("FleetVisual").find_children("*","MeshInstance3D",true,false):
		var label := str(lens.name).to_lower()
		if not ("corolla_lowbeam_emitter" in label):
			continue
		for surface in lens.mesh.get_surface_count():
			var material := lens.get_surface_override_material(surface) as BaseMaterial3D
			if material != null and material.emission_enabled:
				total += 1
	return total
