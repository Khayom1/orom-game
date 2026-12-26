extends SceneTree
## Stock licensed gameplay skin, the real animation controller and an actual
## collision floor, not a model-only visual claim. -- --baseline reports the
## unmodified parent with identical fixed camera-free input and thresholds.
const Visual=preload("res://game/character_visual.gd")
const Punch=preload("res://game/yozgand/solo_punch.gd")
const DT:=1./60.
class Host extends CharacterBody3D:
	var yaw:=0.
	var pitch:=-.08
	var first_person:=false
	var avatar:Node3D
class Session extends CanvasLayer:
	var visitor:CharacterBody3D
	var world:Node3D
var checks:=0
var failed:=0
var baseline:=false
var summary:={}
var trace:Array=[]
var host:Host
var av:Node3D
func _initialize()->void:_run.call_deferred()
func check(ok:bool,tag:String,data:Variant=null)->void:
	checks+=1
	if not ok:failed+=1
	print("ANIMATION_CASE ",tag," ",ok," ",data)
func at(n:String)->Vector3:
	var rig:Skeleton3D=av.skeleton
	return rig.global_transform*rig.get_bone_global_pose(av._bones[n]).origin
func tick(dt:float,v:Vector3,seat:=false,ground:=true)->void:
	av.update_motion(dt,v,seat,false,ground,-PI,false)
func sample(mode:String,t:float)->void:
	var row:={"state":mode,"t":snappedf(t,.0001),"clip":av.active_clip,"phase":str(av.jump_phase)}
	for bone:String in ["Head","Pelvis","L Foot","R Foot","L Hand","R Hand"]:
		var p:=at(bone)-host.position;row[bone]=[snappedf(p.x,.00001),snappedf(p.y,.00001),snappedf(p.z,.00001)]
	trace.append(row)
func _run()->void:
	baseline="--baseline" in OS.get_cmdline_user_args()
	var world:=Node3D.new();root.add_child(world)
	var slab:=StaticBody3D.new();var b:=BoxShape3D.new();b.size=Vector3(12,1,150)
	var shape:=CollisionShape3D.new();shape.shape=b;slab.add_child(shape);slab.position.y=-.5;world.add_child(slab)
	host=Host.new();world.add_child(host);av=Visual.new();host.avatar=av;host.add_child(av)
	var stage:=Session.new();stage.visitor=host;stage.world=world;root.add_child(stage)
	await physics_frame;await physics_frame
	if not av.ready_for_animation:push_error("Stock licensed player/skin not restored");quit(2);return
	check(av.skeleton.get_bone_count()>=60 and av.arms_skeleton!=null,"authored working full and first-person rigs",av.skeleton.get_bone_count())
	var h0:=at("Head");var drift:=0.
	for i in 180:
		tick(DT,Vector3.ZERO);drift=maxf(drift,h0.distance_to(at("Head")))
		if i%8==0:sample("idle",i*DT)
	check(av.active_clip.begins_with("idle") and drift>.001 and host.position==Vector3.ZERO,"living idle while root is stationary",drift)
	for crouch in [false,true]:
		av.set_crouch_walk_pose(1. if crouch else 0.);var changes:=0;var last:=""
		var clips:={}
		for i in 105:
			var speed:float=.90+(.024 if i%2==0 else -.024)
			host.position.z+=speed*DT;tick(DT,Vector3(0,0,speed));var clip:String=av.active_clip
			if i>=30 and clip!=last:changes+=1
			last=clip;clips[clip]=1
			if i%8==0:sample("crouch_walk" if crouch else "walk",i*DT)
		check(changes<=1,"no joystick threshold chatter "+str(crouch),changes);summary["chatter_"+str(crouch)]=changes
	av.set_crouch_walk_pose(0.)
	for i in 46:
		host.position.z+=3.45*DT;tick(DT,Vector3(0,0,3.45))
		if i%5==0:sample("run",i*DT)
	check(av.active_clip=="run","authored run and resolved cadence",av.animator.speed_scale)
	var peak:=0.;var peak_at:=0.;var min_height:=INF
	for i in 20:
		tick(DT,Vector3(0.,2.9-float(i)*.47,1.2),false,false)
		if i%2==0:sample("air",i*DT)
	var base_hip:=at("Pelvis").y
	for i in 24:
		tick(DT,Vector3.ZERO);sample("landing",i*DT);min_height=minf(min_height,at("Pelvis").y)
		var bend:float=av.jump_pose.compression
		if bend>peak:peak=bend;peak_at=(i+1)*DT
	check(peak>.05 and peak_at<=.118 and av.jump_phase==&"grounded","short impact absorption, longer recovery",peak_at);summary["landing_peak_ms"]=peak_at*1000.
	check(min_height<base_hip-.02,"actual pelvis low at landing",base_hip-min_height)
	# Reproduce the controller's real conflicting previous state on an
	# immediate short-tap entry, rather than inventing a substitute driver.
	for i in 8:tick(DT,Vector3(0.,2.,0.),false,false)
	av.solo_punch_weight=.85;av.solo_gesture_shape=.7
	av.set_instant_vehicle_pose(true);sample("seat_entry",0.)
	check(av.active_clip=="sit_chair_idle" and av.solo_punch_weight==0. and av.jump_pose.air_weight==0. and av.jump_phase==&"grounded","seat is not contaminated by previous airborne/fist pose",[av.solo_punch_weight,av.jump_pose.air_weight])
	av.solo_punch_weight=0.;av.solo_gesture_shape=0.
	var seat_at:=host.position;var settled:Vector3
	for i in 40:
		tick(DT,Vector3.ZERO,true);if i%3==0:sample("seated",i*DT)
		if i==35:settled=at("Pelvis")
	check(host.position==seat_at and settled.distance_to(at("Pelvis"))<.03 and av.active_clip=="sit_chair_idle","seat root locked while body settles",settled.distance_to(at("Pelvis")))
	av.set_instant_vehicle_pose(false);sample("seat_exit",0.)
	for i in 20:tick(DT,Vector3.ZERO);sample("seat_exit_settle",i*DT)
	check(av.active_clip.begins_with("idle") and av.jump_phase==&"grounded" and host.position==seat_at,"instant control on exit, no delayed landing")
	var action=Punch.new();action.start();var hand0:=at("R Hand");var hmax:=0.;var peak_w:=0.
	for i in 30:
		if action.active():action.tick(DT,stage,null)
		tick(DT,Vector3.ZERO);hmax=maxf(hmax,hand0.distance_to(at("R Hand")));peak_w=maxf(peak_w,av.solo_punch_weight)
		if i%2==0:sample("fictional_scenery_gesture",i*DT)
	check(peak_w>.92 and hmax>.18 and not action.active() and av.solo_punch_weight==0.,"real hand one gesture then returns to animation",[hmax,peak_w])
	var file:=FileAccess.open("user://code38-animation-"+("baseline" if baseline else "fixed")+".json",FileAccess.WRITE)
	file.store_string(JSON.stringify({"engine":Engine.get_version_info().string,"baseline":baseline,"checks":checks,"failed":failed,"summary":summary,"local_3D_bones_in_meters":trace,"scope":"actual imported gameplay animation sampled natively; neither full district footage nor measured Android performance"}, "\t"))
	print("ANIMATION_CONTINUITY ",checks-failed,"/",checks," ",summary)
	host.free();world.free();stage.free();quit(0 if failed==0 or baseline else 1)
