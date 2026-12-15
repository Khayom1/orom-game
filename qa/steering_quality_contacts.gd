extends SceneTree
## Actual imported rigs and production wheel anchors. This pose regression is
## independent of simulation timing and supplements the assembled cabin render.
const Visual=preload("res://game/character_visual.gd")
const Vehicle=preload("res://game/vehicle.gd")
var checks:Array[Dictionary]=[]
var poses:Array[Dictionary]=[]
func _initialize()->void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func point(value:Vector3)->Array:return [value.x,value.y,value.z]
func has_support(value:Object)->bool:
	return value.get_property_list().any(func(field:Dictionary)->bool:return field.name=="_drive_spine_lean")
func lean(value:Object)->float:
	return float(value.get("_drive_spine_lean")) if has_support(value) else 0.0
func unsupported_grip(value:Object,right:Vector3,left:Vector3,strength:float)->void:
	var grip_bases:Array[Basis]=[]
	if has_support(value):value.call("set_driving_pose",right,left,1.0,strength,grip_bases,false)
	else:value.call("set_driving_pose",right,left,1.0,strength)
func _run()->void:
	var world:=Node3D.new();root.add_child(world)
	var car:=Vehicle.new();car.audio_enabled=false;car.freeze=true;world.add_child(car)
	car.set_process(false);car.set_physics_process(false)
	for model:int in [0,2]:
		var avatar:=Visual.new();avatar.model_index=model;world.add_child(avatar)
		avatar.global_position=car.seat_transform(0).origin+car.global_basis*Vehicle.SEAT_ANIMATION_OFFSET
		var reference:=Visual.new();reference.model_index=model;world.add_child(reference)
		reference.global_position=avatar.global_position
		for angle:float in [-.51,-.34,-.17,0.0,.17,.34,.51]:
			car.steering_angle=angle
			var targets:Array[Vector3]=car.steering_hand_targets()
			for frame:int in 100:
				avatar.set_driving_pose(targets[0],targets[1],1.0)
				avatar.update_motion(1.0/60.0,Vector3.ZERO,true,false,true,0.0,model==0)
				unsupported_grip(reference,targets[0],targets[1],.72)
				reference.update_motion(1.0/60.0,Vector3.ZERO,true,false,true,0.0,model==0)
			var rig:Skeleton3D=avatar.skeleton
			var row:Dictionary={"model":model,"steering_radians":angle,"arms":[],"world_origin":point(avatar.global_position)}
			var fixed_error:=0.0
			var torso_points:Dictionary={}
			for title:String in ["Pelvis","Spine","Head","L Foot","R Foot"]:
				var bone:int=rig.find_bone("Bip01 "+title)
				var current:Vector3=rig.global_transform*rig.get_bone_global_pose(bone).origin
				var prior:Vector3=reference.skeleton.global_transform*reference.skeleton.get_bone_global_pose(bone).origin
				torso_points[title]={"current":point(current),"unassisted":point(prior),"distance_m":current.distance_to(prior)}
				if title!="Head":fixed_error=maxf(fixed_error,current.distance_to(prior))
			row.torso=torso_points
			row.lean_radians=lean(avatar)
			check("seat, feet and spine pivot stay fixed model%d steering%.2f"%[model,angle],fixed_error<.0001,{"maximum_m":fixed_error})
			for index:int in 2:
				var side:String=["R","L"][index]
				var shoulder:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 "+side+" UpperArm")).origin
				var elbow:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 "+side+" Forearm")).origin
				var hand:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 "+side+" Hand")).origin
				var detail:Dictionary={"side":side,"target":point(targets[index]),"shoulder":point(shoulder),"elbow":point(elbow),"hand":point(hand),"wrist_error_m":hand.distance_to(targets[index]),"upper_m":shoulder.distance_to(elbow),"lower_m":elbow.distance_to(hand),"required_reach_m":shoulder.distance_to(targets[index])}
				row.arms.append(detail)
				var old_points:Array[Vector3]=[]
				for title:String in [" UpperArm"," Forearm"," Hand"]:
					old_points.append(reference.skeleton.global_transform*reference.skeleton.get_bone_global_pose(reference.skeleton.find_bone("Bip01 "+side+title)).origin)
				var length_error:float=maxf(absf(float(detail.upper_m)-old_points[0].distance_to(old_points[1])),absf(float(detail.lower_m)-old_points[1].distance_to(old_points[2])))
				check("imported arm lengths stay fixed model%d %s steering%.2f"%[model,side,angle],length_error<.0001,{"maximum_m":length_error})
				check("actual model%d %s steering%.2f wrist reaches production wheel"%[model,side,angle],float(detail.wrist_error_m)<.035,detail)
				if model==0:
					var arms:Skeleton3D=avatar.arms_skeleton
					var copied:Vector3=arms.global_transform*arms.get_bone_global_pose(arms.find_bone("Bip01 "+side+" Hand")).origin
					check("first person copies steering contact %s %.2f"%[side,angle],copied.distance_to(hand)<.001,{"copy_error_m":copied.distance_to(hand)})
			poses.append(row)
		avatar.set_driving_pose(Vector3.ZERO,Vector3.ZERO,0.0)
		for frame:int in 90:avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,0.0,false)
		check("driver model%d releases procedural driving pose"%model,avatar._drive_weight==0.0)
		check("driver model%d releases torso support"%model,lean(avatar)==0.0)
		for frame:int in 90:
			unsupported_grip(avatar,car.steering_hand_targets()[0],car.steering_hand_targets()[1],.94)
			avatar.update_motion(1.0/60.0,Vector3.ZERO,true,false,true,0.0,false)
		check("non-steering two-hand pose opts out even while seated model%d"%model,lean(avatar)==0.0)
		avatar.queue_free();reference.queue_free();await process_frame
	car.queue_free();world.queue_free();await process_frame
	var passed:bool=checks.all(func(row:Dictionary)->bool:return row.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	var report:=FileAccess.open("res://build/steering-quality-contacts.json",FileAccess.WRITE)
	if report==null:push_error("Cannot save steering contact regression");quit(2);return
	report.store_string(JSON.stringify({"passed":passed,"checks":checks,"poses":poses,"scope":"Actual imported player/first-person/resident skin with production seat and wheel anchors; frozen pose contact, no driving/performance/visual acceptance."},"\t"));report.close()
	if passed:print("OROM_STEERING_QUALITY_CONTACTS_OK")
	quit(0 if passed else 1)
