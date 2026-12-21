extends SceneTree
## Real shipped resident rigs. Measure planted sole velocity rather than
## checking names or asserting the same calibration constants as production.
const A:=preload("res://game/people/district_actor.gd")
const P:=preload("res://game/people/people_art.gd")
const G:=preload("res://game/people/resident_gait.gd")
const Cal:=preload("res://game/people/district_schedule.gd")
var passed:=0
var failed:=0
func ck(ok:bool,msg:String)->void:
	if ok:passed+=1
	else:failed+=1;printerr("FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var pool:=P.new();var seen:={}
	for p:Dictionary in Cal.PEOPLE.data:
		if seen.has(p.art):continue
		seen[p.art]=true
		var a:=A.new();a.setup(p,"test","family",PackedVector3Array(),pool)
		root.add_child(a);a.set_physics_process(false)
		ck(a.update_art(false),"art "+str(p.art))
		if not a.anim:continue
		var dt:=1./60.
		for i in 28:
			a._play(.3,dt);a.anim.advance(dt)
		var slow:=a.anim.speed_scale
		for i in 60:
			a._play(1.18,dt);a.anim.advance(dt)
		var fast:=a.anim.speed_scale
		ck(a.current_clip=="walk" and fast>slow*2.8,"speed changes without restarting clip")
		var rig:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
		var foot:=rig.find_bone("Bip01 L Foot")
		var points:=PackedVector3Array()
		var ground:=INF
		for i in 120:
			a.anim.advance(dt)
			var point:Vector3=rig.global_transform*(rig.get_bone_global_pose(foot)*Vector3(.100,.063,0))
			points.append(point);ground=minf(ground,point.y)
		var slips:Array[float]=[]
		for i in range(1,points.size()):
			var delta_z:=points[i-1].z-points[i].z
			if points[i].y<ground+.035 and delta_z>.002:slips.append(absf(1.18-delta_z/dt))
		slips.sort();var med:=slips[slips.size()/2] if not slips.is_empty() else 99.
		ck(slips.size()>=24 and med<.12,"moving stance slip "+str([p.art,slips.size(),med]))
		var saved:=G.phase_of(a.anim)
		ck(a.update_art(true) and a.current_clip=="walk" and absf(saved-G.phase_of(a.anim))<.001,"near transition keeps phase")
		saved=G.phase_of(a.anim)
		ck(a.update_art(false) and a.current_clip=="walk" and absf(saved-G.phase_of(a.anim))<.001,"world transition keeps phase")
		a._play(0.,dt);a.anim.advance(dt)
		ck(a.current_clip=="idle" and is_equal_approx(a.anim.speed_scale,1.),"stops even with prior walking velocity")
		print("GAIT_ART ",p.art," slow=",slow," fast=",fast," support_samples=",slips.size()," median_slip=",med)
		a.queue_free();await process_frame
	ck(seen.size()==6,"all 6 actual resident skins")
	print("RESIDENT_GAIT ",passed,"/",passed+failed);quit(1 if failed else 0)
