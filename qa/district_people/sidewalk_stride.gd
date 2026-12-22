extends SceneTree
## Same runtime fixture on parent/candidate. Crowd walkers accelerate from
## actual rest, collide with the floor, walk at their authored speed and then
## stop at a destination. Measure the world-space slide of their loaded shoe.
const A:=preload("res://game/people/district_actor.gd")
const P:=preload("res://game/people/people_art.gd")
const Cal:=preload("res://game/people/district_schedule.gd")
const DT:=1./60.
var fail:=0
var count:=0
func ck(ok:bool,msg:String)->void:
	count+=1
	if not ok:fail+=1;printerr("FAIL ",msg)
func _initialize()->void:run.call_deferred()
func run()->void:
	var floor_:=StaticBody3D.new();var box:=BoxShape3D.new()
	box.size=Vector3(50,1,55)
	var col:=CollisionShape3D.new();col.shape=box;floor_.add_child(col);floor_.position.y=-.5;root.add_child(floor_)
	var pool:=P.new();var seen:={};var actors:=[]
	for p:Dictionary in Cal.PEOPLE.data:
		if seen.has(p.art):continue
		seen[p.art]=true
		var a:=A.new();var x:=float(actors.size())*1.8
		a.setup(p,"sidewalk","family",PackedVector3Array(),pool);root.add_child(a)
		a.position=Vector3(x,0,0);a.follow_once(PackedVector3Array([Vector3(x,0,5.5)]))
		ck(a.update_art(true),"visible resident "+str(p.art))
		var rig:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
		actors.append({"a":a,"rig":rig,"foot":rig.find_bone("Bip01 L Foot"),"frames":[],"floor":INF,"last":-1.})
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	for i in 550:
		await physics_frame
		for item:Dictionary in actors:
			var a:CharacterBody3D=item.a
			if i<60 or a.guided_arrived or not a.is_on_floor() or a.current_clip!="walk":continue
			var t:float=a.anim.current_animation_position
			if t==item.last:continue # measure across actual visible updates, not held renders
			item.last=t
			var rig:Skeleton3D=item.rig
			var w:Vector3=rig.global_transform*(rig.get_bone_global_pose(item.foot)*Vector3(.10,.063,0))
			item.frames.append([i,w,a.position.z]);item.floor=minf(item.floor,w.y)
	for item:Dictionary in actors:
		var a:CharacterBody3D=item.a;var frames:Array=item.frames;var rates:Array[float]=[]
		for i in range(1,frames.size()):
			var prev:Array=frames[i-1];var next:Array=frames[i]
			var local_forward:float=(next[1].z-next[2])-(prev[1].z-prev[2])
			if next[1].y>float(item.floor)+.035 or local_forward>=-.002:continue
			rates.append(absf(next[1].z-prev[1].z)/((next[0]-prev[0])*DT))
		rates.sort()
		var med:=rates[rates.size()/2] if not rates.is_empty() else 99.
		ck(a.guided_arrived and a.current_clip=="idle" and a.distance_walked>5.2,"finished actual route")
		ck(rates.size()>=25,"sufficient planted foot samples")
		if not baseline:ck(med<.15,"median planted slide "+str([a.person.art,med]))
		print("SIDEWALK ",a.person.art," samples=",rates.size()," median_slide_mps=",med)
		if not baseline:
			var initial:float=a.y_face
			var target:Vector3=a.global_position+Vector3(sin(initial+PI),0,cos(initial+PI))*2.
			a.face_listener(target)
			ck(is_equal_approx(initial,a.y_face),"no instant half-turn")
			var max_angle:=0.;var prev_angle:=initial
			for sample in 106:
				await physics_frame
				max_angle=maxf(max_angle,absf(angle_difference(prev_angle,a.y_face)));prev_angle=a.y_face
			ck(max_angle<.051 and absf(angle_difference(a.y_face,initial+PI))<.025,"controlled turn with arrival")
		a.queue_free()
	await process_frame;floor_.free()
	print("RESIDENT_SIDEWALK ",count-fail,"/",count);quit(1 if fail else 0)
