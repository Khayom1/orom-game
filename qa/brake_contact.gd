extends SceneTree
const Visual=preload("res://game/character_visual.gd")
const DT:=1./60.
func _initialize()->void:call_deferred("run")
func probe(a:Node3D,s:String)->Vector3:
	var f:Transform3D=a.skeleton.global_transform*a.skeleton.get_bone_global_pose(a._bones[s+" Foot"])
	return f*a.SOLE_MARKER
func xz(v:Vector3)->Vector2:return Vector2(v.x,v.z)
func run()->void:
	var floor_body:=StaticBody3D.new()
	var shape:=BoxShape3D.new();shape.size=Vector3(100,1,400)
	var col:=CollisionShape3D.new();col.shape=shape;floor_body.add_child(col)
	floor_body.position.y=-.5;root.add_child(floor_body)
	await physics_frame;await physics_frame
	var drifts:=PackedFloat32Array()
	var supports:=0
	var left:=0
	var tripmax:=0.
	var worst_support_height:=0.
	var clips:=0
	var unexpected:=0
	var guards:=0
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	for model:int in [0,4]:
		var actor:=Node3D.new();root.add_child(actor)
		var av:=Visual.new();av.model_index=model;actor.add_child(av)
		if not av.ready_for_animation:quit(2);return
		for pace:float in [1.17,3.45]:
			for offset in 10:
				var yaw:float=(offset%3)*PI/2.
				var forward:=Vector3(sin(yaw),0,cos(yaw))
				actor.position=Vector3.ZERO
				for i in 55:av.update_motion(DT,Vector3.ZERO,false,false,true,yaw-PI,false)
				for i in (110+offset*7):
					actor.position+=forward*pace*DT
					av.update_motion(DT,forward*pace,false,false,true,yaw-PI,false)
				var prev:Dictionary={}
				for i in 12:
					var v:=pace*(12-i)/12.
					actor.position+=forward*v*DT
					av.update_motion(DT,forward*v,false,false,true,yaw-PI,false)
				for side:String in ["L","R"]:prev[side]=probe(av,side)
				var support: String="L" if prev.L.y<=prev.R.y else "R"
				var start:Vector3=prev[support]
				var dist:=0.
				var clip:=false
				var peakstep:=0.
				var lift:=0.
				var lowest:=100.
				var other: String="R" if support=="L" else "L"
				var trajectory:=[]
				for i in 48:
					av.update_motion(DT,Vector3.ZERO,false,false,true,yaw-PI,false)
					var cur:=probe(av,support)
					var oth:=probe(av,other)
					if i<=11:
						dist=maxf(dist,xz(cur-start).length())
						lift=maxf(lift,cur.y-start.y)
					lowest=minf(lowest,minf(cur.y,oth.y))
					if i in range(6,13):worst_support_height=maxf(worst_support_height,cur.y)
					for side:String in ["L","R"]:
						var pos:=probe(av,side)
						peakstep=maxf(peakstep,pos.distance_to(prev[side]));prev[side]=pos
					if i<=11 and cur.y>start.y+.06:clip=true
					if i%6==0:trajectory.append([i,snappedf(cur.x-start.x,.001),snappedf(cur.z-start.z,.001),snappedf(cur.y,.001),snappedf(oth.y,.001)])
				if not av.active_clip.begins_with("idle"):unexpected+=1
				if clip:clips+=1
				if support=="L":left+=1
				if start.y<.07 and start.y>-.05:
					supports+=1;drifts.append(dist)
				tripmax=maxf(tripmax,peakstep)
				print("CONTACT ",model," ",pace," ",offset," ",support," y=",snappedf(start.y,.001)," drift=",snappedf(dist,.001)," lift=",snappedf(lift,.001)," peak=",snappedf(peakstep,.001)," low=",snappedf(lowest,.001)," path=",trajectory)
		if not baseline:
			for mode:String in ["phone","seat","air","first_person","crouch","water","market","lod"]:
				for tick in 95:
					actor.position.z+=1.17*DT
					av.update_motion(DT,Vector3(0,0,1.17),false,false,true,-PI,false)
				av.update_motion(DT,Vector3.ZERO,false,false,true,-PI,false)
				var began:bool=not av._brake_from.is_empty()
				av.held_pose_update=(func(_delta:float)->void:pass) if mode=="phone" else Callable()
				av.set_crouch_walk_pose(.8 if mode=="crouch" else 0.)
				av.set_market_activity(&"wait" if mode=="market" else &"")
				if mode=="seat":av.set_instant_vehicle_pose(true)
				av.update_motion(.10 if mode=="lod" else DT,Vector3.ZERO,mode=="seat",mode=="water",mode!="air",-PI,mode=="first_person")
				if began and av._brake_from.is_empty():guards+=1
				else:push_error("guard "+mode+" began="+str(began))
				av.set_instant_vehicle_pose(false);av.set_crouch_walk_pose(0.);av.set_market_activity(&"");av.held_pose_update=Callable()
				for tick in 90:av.update_motion(DT,Vector3.ZERO,false,false,true,-PI,false)
		actor.free()
	drifts.sort()
	print("BRAKE_CONTACT ",JSON.stringify({"samples":supports,"left":left,"early_lift_above_6cm":clips,"peak_step":tripmax,"p50":drifts[drifts.size()/2],"p90":drifts[floori(drifts.size()*.90)],"max":drifts[-1],"wrong_clip":unexpected,"guards":guards,"max_support_y_m":worst_support_height}))
	var ok:=supports==40 and left>0 and left<40 and unexpected==0
	if not baseline:
		ok=ok and drifts[-1]<.01 and drifts[drifts.size()/2]<.004 and worst_support_height<.012 and tripmax<.13 and clips==0 and guards==16
	floor_body.free()
	quit(0 if ok else 1)
