extends SceneTree
## Exploratory authored Astra entry-art geometry gate. Not an in-game
## implementation, optical certification, or production seat/physics change.
const Preview=preload("res://prototypes/astra_studio/viewer/entry.gd")
const Candidate=preload("res://qa/veylroad_astra_entry_pose_candidate.gd")
const Stage=preload("res://game/yozgand/fleet/runtime/stage/stage_vehicle.gd")
const Visual=preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
const Orders=preload("res://game/yozgand/district_car_orders.gd")
const Avatar=preload("res://game/character_visual.gd")
const Seat=preload("res://game/yozgand/chassis_seat_constraint.gd")
const MASK:=1<<19
var tests:=0
var failed:=0
func ck(ok:bool,label:String)->void:
	tests+=1;if not ok:failed+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:run.call_deferred()
func ticks(n:int)->void:
	for i in n:await physics_frame
func point(rig:Skeleton3D,name:String)->Vector3:
	return rig.to_global(rig.get_bone_global_pose(rig.find_bone("Bip01 "+name)).origin)
func run()->void:
	var world:=Node3D.new();root.add_child(world)
	var order:=Orders.new();var art:=Visual.new();var store:=Condition.new(true);var car:=Stage.new()
	if not car.init_stage(order._row_for("opel_astra_g"),art,store):car.free();quit(2);return
	car.freeze=true;car.position=-car.get_visual_datum_local_m();world.add_child(car);car.far_visual(false)
	var door:=car.find_child("DoorFL",true,false) as Node3D
	if door==null:quit(2);return
	door.transform=door.transform*Transform3D(Basis(Vector3.UP,deg_to_rad(-58.)),Vector3.ZERO)
	var avatar:=Avatar.new();world.add_child(avatar)
	if not avatar.ready_for_animation:quit(2);return
	var body_rest:=avatar.body.transform
	# Native detailed source, collision probes exist only for this QA run.
	var count:=0
	for mesh:MeshInstance3D in car._art.near[0].find_children("*","MeshInstance3D",true,false):
		if mesh.mesh==null:continue
		for surface in mesh.mesh.get_surface_count():
			var isolated:=ArrayMesh.new()
			isolated.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.mesh.surface_get_arrays(surface))
			var shape:=isolated.create_trimesh_shape()
			if shape==null:continue
			var material:=mesh.get_active_material(surface)
			var material_name:=material.resource_name if material!=null else "unnamed"
			var piece:=StaticBody3D.new();piece.name=("Probe_"+str(mesh.name)+"_"+material_name).validate_node_name();piece.collision_layer=MASK;piece.collision_mask=0
			var collision:=CollisionShape3D.new();collision.shape=shape;piece.add_child(collision)
			world.add_child(piece);piece.global_transform=mesh.global_transform;count+=1
	await ticks(2)
	ck(count>4,"actual open-door Astra mesh collision fixtures built from native art")
	var preview:RefCounted=Candidate.new() if "--candidate" in OS.get_cmdline_user_args() else Preview.new();preview.actor=avatar.body;preview.skeleton=avatar.skeleton;preview.player=avatar.animator
	avatar.animator.play("sit_down_chair",0.);avatar.animator.advance(0.)
	var space:=world.get_world_3d().direct_space_state
	var sphere:=SphereShape3D.new();var query:=PhysicsShapeQueryParameters3D.new();query.shape=sphere;query.collision_mask=MASK
	if "--sweep" in OS.get_cmdline_user_args():
		var options:Array=[]
		sphere.radius=.065
		for x:float in [-.55,0.,.55]:
			for y:float in [-.55,0.,.55]:
				for z:float in [-.55,0.,.55]:
					preview.right_bias=Vector3(x,y,z)
					var collisions:=0
					preview.invalid_solves=0
					avatar.skeleton.reset_bone_poses()
					avatar.animator.play("sit_down_chair",0.);avatar.animator.seek(0.,true)
					for frame in range(68,166):
						preview.pose(float(frame)/60.);avatar.body.global_position.z-=.037
						query.transform.origin=point(avatar.skeleton,"R Calf")
						if not query.transform.origin.is_finite() or not space.intersect_shape(query,1).is_empty():collisions+=1
					if preview.invalid_solves>0:collisions+=10000
					options.append({"bias":preview.right_bias,"sampled_contacts":collisions})
		options.sort_custom(func(x:Dictionary,y:Dictionary)->bool:return x.sampled_contacts<y.sampled_contacts)
		print("KNEE_SWEEP_TOP ",options.slice(0,12)," total=",options.size())
		quit(0);return
	var previous:Dictionary={};var worst:=0.;var worst_detail:Dictionary={};var overlap:Dictionary={};var hit_detail:Dictionary={}
	var bones:Dictionary={"Head":.10,"Spine1":.08,"L Forearm":.045,"R Forearm":.045,"L Calf":.065,"R Calf":.065}
	for frame in 235:
		var t:=float(frame)/60.
		preview.pose(t)
		avatar.body.global_position.z-=.037
		if frame in [0,30,90,130,160,165,168,169,170,171,172,180,200,234]:
			print("ENTRY_SAMPLE ",frame," anim=",avatar.animator.current_animation_position," length=",avatar.animator.current_animation_length," pelvis=",point(avatar.skeleton,"Pelvis")," head=",point(avatar.skeleton,"Head")) # runtime source registration
		for name:String in ["Head","Pelvis","L Foot","R Foot"]:
			var p:=point(avatar.skeleton,name)
			if previous.has(name):
				var distance:float=p.distance_to(previous[name])
				if distance>worst:
					worst=distance;worst_detail={"joint":name,"frame":frame,"from":previous[name],"to":p}
			previous[name]=p
		for name:String in bones:
			sphere.radius=bones[name]
			query.transform.origin=point(avatar.skeleton,name)
			var hits:=space.intersect_shape(query,4)
			if not hits.is_empty():
				overlap[name]=int(overlap.get(name,0))+1
				for hit:Dictionary in hits:
					var key:=name+":"+str(hit.collider.name)
					if not hit_detail.has(key):hit_detail[key]={"first":frame,"last":frame,"frames":0}
					hit_detail[key].last=frame;hit_detail[key].frames+=1
		# Native rig is evaluated on every actual sample, not a render fake.
	ck(worst<.10,"review-only path continuous at 60 Hz, max joint step "+str(worst))
	if "--candidate" in OS.get_cmdline_user_args():ck(preview.invalid_solves==0,"no degenerate or non-finite IK solve")
	print("ASTRA_ENTRY_PROBE_OVERLAP ",overlap," detail=",hit_detail," worst=",worst_detail)
	ck(overlap.is_empty(),"head/spine/limb sphere clearance on actual detailed open-door art")
	var last_pelvis:=point(avatar.skeleton,"Pelvis")
	print("CANDIDATE_END_LEGS ",point(avatar.skeleton,"L Calf")," ",point(avatar.skeleton,"R Calf")," soles ",point(avatar.skeleton,"L Foot")," ",point(avatar.skeleton,"R Foot"))
	avatar.body.transform=body_rest
	var cushion:Vector3=car.get_visual_datum_local_m()+Vector3(-.36,.446,.005)
	avatar.global_transform=car.global_transform*Seat.frame("opel_astra_g",0,cushion)
	avatar.set_instant_vehicle_pose(true)
	avatar.set_cabin_feet(car,Seat.foot_points(car,0,cushion),Seat.foot_pitch(car,0),Seat.foot_knee_bias(car,0))
	avatar._apply_cabin_feet()
	print("NATIVE_END_LEGS ",point(avatar.skeleton,"L Calf")," ",point(avatar.skeleton,"R Calf")," soles ",point(avatar.skeleton,"L Foot")," ",point(avatar.skeleton,"R Foot"))
	var baseline:Dictionary={}
	for name:String in bones:
		sphere.radius=bones[name]
		query.transform.origin=point(avatar.skeleton,name)
		for hit:Dictionary in space.intersect_shape(query,8):
			baseline[name+":"+str(hit.collider.name)]=point(avatar.skeleton,name)
	print("NATIVE_SEAT_BASELINE_OVERLAP ",baseline)
	var end_gap:=last_pelvis.distance_to(point(avatar.skeleton,"Pelvis"))
	print("ASTRA_ENTRY_ENDPOINT_GAP ",end_gap)
	ck(end_gap<.10,"preview final pelvis matches actual runtime seat pose")
	print("ASTRA_ENTRY_POSE_PROBE ",tests-failed,"/",tests," exploratory only")
	quit(1 if failed else 0)
