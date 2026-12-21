extends SceneTree
## Existing native actor, authored clip and rigs on a controlled flat ground
## surface. Low-ankle window is a stance proxy, not a shoe-sole contact claim.
const Actor=preload("res://game/people/district_actor.gd")
const Pool=preload("res://game/people/people_art.gd")
const Calendar=preload("res://game/people/district_schedule.gd")
func _initialize()->void:run.call_deferred()
func q(sorted:Array, percentile:float)->float:
	if sorted.is_empty():return -1.
	return float(sorted[clampi(roundi((sorted.size()-1)*percentile),0,sorted.size()-1)])
func run()->void:
	var floor:=StaticBody3D.new();floor.collision_layer=1;floor.position.y=-.3
	var c:=CollisionShape3D.new();var b:=BoxShape3D.new();b.size=Vector3(170.,.6,170.);c.shape=b;floor.add_child(c);root.add_child(floor)
	var rows:=[]
	for key:String in ["F01M01","F01M02","F02M03"]:
		for p:Dictionary in Calendar.PEOPLE.data:
			if p.art==key and p.category in ["adult","elder"]:rows.append(p);break
	var pool:=Pool.new()
	if rows.size()!=3:printerr("Missing canonical adult/elder rig");quit(2);return
	var demand:bool="--cadence-gate" in OS.get_cmdline_user_args()
	var gates:=0
	for row:Dictionary in rows:
		var a:=Actor.new();a.setup(row,"y_school","neighbor_visit",PackedVector3Array(),pool)
		a.position=Vector3(0,.025,0);root.add_child(a)
		if not a.update_art(true):quit(2);return
		var s:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
		var ids:=[s.find_bone("Bip01 L Foot"),s.find_bone("Bip01 R Foot")]
		if -1 in ids:quit(3);return
		for i in 24:await physics_frame
		a.follow_once(PackedVector3Array([Vector3(0,0,40)]))
		var hist:=[[],[]];var support:=[]
		for i in 660:
			await physics_frame
			if i<70 or i%2!=0:continue
			support.append(a.is_on_floor())
			for side:int in 2:
				var pos:Vector3=s.to_global(s.get_bone_global_pose(ids[side]).origin)
				hist[side].append(pos)
		var absolute:=[];var signed_runs:=[]
		for steps:Array in hist:
			var ys:Array=steps.map(func(v:Vector3)->float:return v.y);ys.sort()
			var low:=q(ys,.20)+.008;var amount:=0.;var signed:=0.
			for i in range(1,steps.size()):
				var old:Vector3=steps[i-1];var curr:Vector3=steps[i]
				if maxf(old.y,curr.y)<=low:
					amount+=Vector2(curr.x-old.x,curr.z-old.z).length();signed+=curr.z-old.z
				else:
					if amount>.002:absolute.append(amount);signed_runs.append(signed)
					amount=0.;signed=0.
		absolute.sort();signed_runs.sort()
		print("OROM_STRIDE_PROXY ",row.art," age=",row.age," near=",a.is_near," stable_floor=",support.count(true),"/",support.size()," low_ankle_windows=",absolute.size()," median_drift_m=",q(absolute,.5)," signed_median_z=",q(signed_runs,.5)," p90=",q(absolute,.9)," clip_speed=",a.anim.get_playing_speed()," walk_speed=",a.speed)
		if support.count(true)==295 and absolute.size()>=12 and q(absolute,.5)<=.08 and q(absolute,.9)<=.105:gates+=1
		a.queue_free();await process_frame;await physics_frame
	print("ADULT_EXPLORATORY_STRIDE_GATE ",gates,"/3")
	floor.queue_free();await process_frame;quit(1 if demand and gates!=3 else 0)
