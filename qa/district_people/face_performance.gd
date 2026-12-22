extends SceneTree
const Face:=preload("res://game/people/face_performance.gd")
const Art:=preload("res://game/people/people_art.gd")
const Cal:=preload("res://game/people/district_schedule.gd")
const Words:=preload("res://game/people/dialogue.json")
var good:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	if ok:good+=1
	else:bad+=1;printerr("FACE_FAIL ",msg)
func _initialize()->void:launch.call_deferred()
func launch()->void:
	var kinds:=0;var total:=0;var points:=0
	for k:String in Words.data:
		for i in Words.data[k].size():
			var id:="%s_%d"%[k,i];var row:Array=Face.Mouth.data.lines.get(id,[])
			var wave:AudioStream=load("res://game/people/voices/"+id+".res")
			if row.size()!=2 or not wave:ck(false,"missing original offline voice/envelope "+id);continue
			var ms:=float(row[0])*.001;total+=1
			ck(absf(ms-wave.get_length())<.06,"envelope belongs to exact shipped audio "+id)
			var peak:=0.;var dark:=0;var bright:=0
			for frame in maxi(int(ms*18.),1):
				var l:=Face.level(row,float(frame)/18.);peak=maxf(peak,l);points+=1
				if l<.3:dark+=1
				if l>.65:bright+=1
			ck(peak>.62 and bright>=1 and dark>=1 and Face.level(row,-1.)==0. and Face.level(row,ms+.06)==0.,"line has quiet and clearly articulated syllables "+id)
		kinds+=1
	var owner:=Art.new();var faces:={};var changed:=0
	for p:Dictionary in Cal.PEOPLE.data:
		var shape:=Face.profile(p)
		ck((shape==Vector3.ONE if p.own_art else shape.x>.94 and shape.x<1.06 and shape.y>.96 and shape.y<1.04),"bounded named proportions "+p.id)
		if not p.own_art:faces[shape]=true
	for key:String in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04"]:
		var sc:PackedScene=owner.get_scene(key,false)
		for i in 1000:
			if sc:break
			await process_frame;sc=owner.get_scene(key,false)
		if not sc:ck(false,"missing skin "+key);continue
		var rig:=sc.instantiate();root.add_child(rig)
		var sk:Skeleton3D=rig.find_children("*","Skeleton3D",true,false)[0]
		var jaw:=sk.find_bone("Bip01 Jaw")
		var old:=sk.get_bone_rest(jaw).basis.get_rotation_quaternion()
		Face.jaw(sk,1.);var open:=sk.get_bone_pose_rotation(jaw)
		Face.jaw(sk,0.);var close:=sk.get_bone_pose_rotation(jaw)
		ck(open.angle_to(old)>.115 and close.angle_to(old)<.001,"authored real jaw opens then returns to neutral: "+key)
		Art.detach_rig_mesh(rig);rig.queue_free();await process_frame;changed+=1
	ck(faces.size()>=32 and changed==6,"identities and all six actual jaw rigs")
	print("FACE_NATIVE ",good,"/",good+bad," roles=",kinds," lines=",total," samples=",points," shapes=",faces.size()," rigs=",changed)
	quit(1 if bad else 0)
