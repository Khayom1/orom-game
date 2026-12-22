extends SceneTree
## Moving-rig test, not a visual-quality score: sample authored shoe soles over
## a real Godot floor while translating at a measured, constant speed. Run the
## same script against the parent with -- --baseline to obtain comparable data.
const Visual=preload("res://game/character_visual.gd")
const DT:=1./60.
var passed:=0
var failed:=0
func _initialize()->void:call_deferred("_run")

func check(ok:bool,label:String)->void:
	if ok:passed+=1
	else:failed+=1;push_error(label)

func _run()->void:
	var floor_body:=StaticBody3D.new()
	var box:=BoxShape3D.new();box.size=Vector3(40.,1.,400.)
	var floor_shape:=CollisionShape3D.new();floor_shape.shape=box
	floor_body.add_child(floor_shape);floor_body.position.y=-.5;root.add_child(floor_body)
	await physics_frame
	await physics_frame
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	for model:int in [0,4]:
		var actor:=Node3D.new()
		root.add_child(actor)
		var av:=Visual.new()
		av.model_index=model
		actor.add_child(av)
		check(av.ready_for_animation,"authored skin "+str(model))
		for pace:float in [.60,1.17,2.35,3.45,4.70]:
			actor.position=Vector3.ZERO
			var prior:Array[Vector3]=[Vector3.INF,Vector3.INF]
			var samples:=0
			var total:=0.
			for tick in range(300):
				actor.position.z+=pace*DT
				av.update_motion(DT,Vector3(0.,0.,pace),false,false,true,-PI,false)
				for side in range(2):
					var id:int=av._bones["L Foot" if side==0 else "R Foot"]
					var pose:Transform3D=av.skeleton.global_transform*av.skeleton.get_bone_global_pose(id)
					var sole:Vector3=pose*Vector3(.100,.063,0.)
					if tick>=60 and absf(sole.y)<.034 and absf(prior[side].y)<.034 and -pose.basis.x.normalized().y>.82:
						total+=absf(sole.z-prior[side].z)/DT
						samples+=1
					prior[side]=sole
			var slip:=total/maxi(samples,1)
			print("SOLE ",model," pace=",pace," samples=",samples," slip_mps=",snappedf(slip,.0001))
			check(samples>=30,"finite support samples")
			if not baseline:check(slip<maxf(.35,.30*pace),"support shoe sliding "+str([model,pace,slip]))
		for edge:float in [.90,2.70]:
			var changes:=0
			var last:=""
			for tick in range(90):
				var s:=edge+(.026 if tick%2==0 else -.026)
				av.update_motion(DT,Vector3(0,0,s),false,false,true,-PI,false)
				if tick>5 and av.active_clip!=last:changes+=1
				last=av.active_clip
			print("CHATTER ",model," edge=",edge," replays=",changes)
			if not baseline:check(changes==0,"gaits should not restart around a threshold")
		if not baseline:
			for tick in range(40):av.update_motion(DT,Vector3(0,0,1.17),false,false,true,-PI,false)
			var from_phase:float=av.animator.current_animation_position/av.animator.current_animation_length
			av.update_motion(DT,Vector3(0,0,3.45),false,false,true,-PI,false)
			var to_phase:float=fposmod(av.animator.current_animation_position/av.animator.current_animation_length+.50,1.)
			check(av.active_clip=="run" and absf(wrapf(to_phase-from_phase,-.5,.5))<.065,"carry same supporting leg into run")
			av.update_motion(DT,Vector3.ZERO,false,false,true,-PI,false)
			check(av.active_clip.begins_with("idle"),"stationary actor leaves gait")
			av.set_instant_vehicle_pose(true)
			av.update_motion(DT,Vector3(1,0,1),true,false,true,-PI,false)
			check(av.active_clip=="sit_chair_idle","vehicle seat still owns pose")
		actor.free()
	floor_body.free()
	print("AUTHORED_GAIT ",passed,"/",passed+failed)
	quit(1 if failed else 0)
