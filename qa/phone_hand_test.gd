extends SceneTree
## Regression for an observed full-player phone UI occlusion: checking a wrist
## alone missed an authored thumb reaching through the physical screen.
const Visual=preload("res://game/character_visual.gd")
const Phone=preload("res://game/phone.gd")
const Model=preload("res://game/phone_model.gd")
const HandSkin=preload("res://qa/hand_skin.gd")
var checks: Array[Dictionary]=[]
func _initialize()->void:_run.call_deferred()
func check(label:String,passed:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":passed,"detail":detail})
	print(("PASS " if passed else "FAIL ")+label+" "+str(detail))
func _run()->void:
	var world:=Node3D.new();root.add_child(world)
	var phone:=Phone.new()
	phone.model=Node3D.new();world.add_child(phone.model)
	Model.build(phone.model)
	for model_index in [0,2]:
		var avatar:=Visual.new();avatar.model_index=model_index;world.add_child(avatar)
		for yaw in [0.0,1.2]:
			var heading:=Basis(Vector3.UP,yaw)
			if model_index==0:
				phone.model.global_transform=Transform3D(heading*Basis(Vector3.UP,-.27)*Basis(Vector3.RIGHT,-.58)*Basis(Vector3.FORWARD,.015),heading*Vector3(.14,1.40,-.31))
			else:
				phone.model.global_transform=Transform3D(heading*Basis(Vector3.RIGHT,.12)*Basis(Vector3.FORWARD,.025),heading*Vector3(.16,1.34,-.33))
			# The player and residents use distinct physical grips of the same handset.
			var grip:Basis=phone.grip_basis() if model_index==0 else phone.model.global_basis
			var target:Vector3=phone.hand_target() if model_index==0 else phone.model.to_global(Model.GRIP_OFFSET)
			for i in 65:
				avatar.set_phone_pose(target,1.0,grip)
				avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,yaw,model_index==0)
			var rig:Skeleton3D=avatar.skeleton
			var wrist:Vector3=rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 R Hand")).origin
			check("actual model %d yaw %.1f wrist reaches case"%[model_index,yaw],wrist.distance_to(target)<.03,wrist.distance_to(target))
			var maximum_z:float=-INF
			var thumb_maximum:float=-INF
			for digit in 5:
				for joint in 3:
					var name:="Bip01 R Finger%d%s"%[digit,"" if joint==0 else str(joint)]
					var pose:=rig.get_bone_global_pose(rig.find_bone(name))
					var point:=phone.model.to_local(rig.global_transform*(pose.origin+pose.basis.x*.010))
					maximum_z=maxf(maximum_z,point.z)
					if digit==0:thumb_maximum=maxf(thumb_maximum,point.z)
			check("actual model %d yaw %.1f digits stay behind screen"%[model_index,yaw],maximum_z < -.006,{"foremost_digit_z":maximum_z,"thumb_z":thumb_maximum,"screen_front_z":.0043})
			var skin:Dictionary=HandSkin.phone_contacts(avatar,phone.model.global_transform,HandSkin.points(avatar,"R"))
			check("actual model %d yaw %.1f weighted skin clears glass and solid case"%[model_index,yaw],skin.vertices>100 and skin.screen_intrusions==0 and skin.deep_case_intrusions==0,skin)
			check("actual model %d yaw %.1f all five digit surfaces contact the case"%[model_index,yaw],skin.digits.size()==5 and skin.digits.values().all(func(distance):return distance<.008),skin.digits)
			var left:=heading.inverse()*(rig.global_transform*rig.get_bone_global_pose(rig.find_bone("Bip01 L Hand")).origin)
			check("actual model %d yaw %.1f unused arm clears phone camera"%[model_index,yaw],left.y<1.02 and left.x<-.22,left)
			if model_index==0:
				var arms:Skeleton3D=avatar.arms_skeleton
				var fp_wrist:=arms.global_transform*arms.get_bone_global_pose(arms.find_bone("Bip01 R Hand")).origin
				check("first-person skin copies the corrected contact pose yaw %.1f"%yaw,fp_wrist.distance_to(wrist)<.001)
		avatar.set_phone_pose(Vector3.ZERO,0.0)
		for i in 60:avatar.update_motion(1.0/60.0,Vector3.ZERO,false,false,true,0.0,false)
		check("model %d releases phone solver after pocketing"%model_index,avatar._phone_weight==0.0 and not avatar._first_person)
		avatar.queue_free();await process_frame
	phone.free();world.queue_free();await process_frame
	var all_ok:=true
	for row in checks:all_ok=all_ok and row.passed
	FileAccess.open("res://build/phone-hand.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":all_ok,"checks":checks,"scope":"Actual imported full player, first-person arms and resident rig contacts; complements native visual inspection, not a pixel-level occlusion guarantee"},"\t"))
	if all_ok:print("OROM_PHONE_HAND_OK: actual thumb clearance, wrist contacts, resting arm and first-person pose")
	quit(0 if all_ok else 1)
