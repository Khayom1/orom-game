extends SceneTree
## Real civilian body, skeleton and work props, controlled native physics.
## Runs negative and positive turns, a negative-Z block, repeating LOD and
## opposite directions on a configured slope. Not a city/performance test.
const Actor=preload("res://game/people/district_actor.gd")
const Pool=preload("res://game/people/people_art.gd")
const Calendar=preload("res://game/people/district_schedule.gd")
const Props=preload("res://game/people/work_kit.gd")
var pool:=Pool.new()
var total:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool, label:String)->void:
	total+=1
	if not ok:failures+=1;printerr("ADULT_MOTION_FAIL ",label)
func ring(root_node:Node3D,pos:Vector3,extents:Vector3,grade:float)->StaticBody3D:
	var node:=StaticBody3D.new()
	var b:=BoxShape3D.new();b.size=extents
	var c:=CollisionShape3D.new();c.shape=b;node.add_child(c)
	var slope:=Basis(Vector3.BACK,atan(grade))
	node.transform=Transform3D(slope,pos-slope.y*extents.y*.5)
	node.collision_layer=1;root_node.add_child(node)
	return node
func civilian(id:String)->Dictionary:
	for r:Dictionary in Calendar.PEOPLE.data:
		if r.id==id:return r
	return {}
func add_pedestrian(place:Node3D,row:Dictionary,p:Vector3)->CharacterBody3D:
	var a:=Actor.new();a.setup(row,"test_public","neighbor_visit",PackedVector3Array(),pool)
	a.position=p+Vector3.UP*.025;place.add_child(a)
	if not a.update_art(true):a.queue_free();return null
	return a
func prop_probe(a:CharacterBody3D)->Dictionary:
	var stats:={"max":0.,"samples":0}
	var k:=Props.kind(a.person)
	var items:Array[Node]=a.body_art.find_children("Work_*","MeshInstance3D",true,false)
	if k.is_empty():return {"max":0. if items.is_empty() else INF,"samples":1}
	if items.size()!=1:return {"max":INF,"samples":0}
	var prop:MeshInstance3D=items[0]
	if prop.name!="Work_"+k or prop.mesh.get_surface_count()!=1:return {"max":INF,"samples":0}
	var rig:Skeleton3D=a.body_art.find_children("*","Skeleton3D",true,false)[0]
	var hand:=rig.find_bone("Bip01 L Hand")
	if hand<0:return {"max":INF,"samples":0}
	# Skeleton modifiers expose the actual final pose only within this
	# notification. Reading from an arbitrary physics tick gets pre-modifier
	# arm transform, not the pose that the render-side work prop uses.
	rig.skeleton_updated.connect(func():
		if not is_instance_valid(prop):return
		var palm:=rig.to_global(rig.get_bone_global_pose(hand).origin)
		stats.max=maxf(stats.max,palm.distance_to(prop.global_position));stats.samples+=1
	)
	return stats
func step(n:int)->void:
	for i in n:await physics_frame
func turns(row:Dictionary)->void:
	var w:=Node3D.new();root.add_child(w);ring(w,Vector3.ZERO,Vector3(30.,.30,30.),0.)
	await step(4)
	var a:=add_pedestrian(w,row,Vector3.ZERO)
	if not a:check(false,"mount native adult turn rig");w.queue_free();return
	await step(14)
	var path:=PackedVector3Array([Vector3(0.,0,-2.6),Vector3(-4.,0,-2.6),Vector3(-4.,0,2.1),Vector3(-.6,0,2.1),Vector3(-.6,0,-.2)])
	a.follow_once(path)
	var old:=a.global_position;var max_step:=0.;var max_prop:=0.;var on_floor:=0;var elapsed:=0;var directions:={};var probes:=[prop_probe(a)];var lod:=0
	var id:=a.get_instance_id();var speed_low:=3.;var speed_high:=0.;var above_half:=false
	for i in 2100:
		await physics_frame;elapsed+=1
		var delta:=a.global_position-old;old=a.global_position;max_step=maxf(max_step,delta.length())
		on_floor+=int(a.is_on_floor())
		if delta.length()>.010:
			var v:=Vector2(delta.x,delta.z)
			var facing:=Vector2(sin(a.y_face),cos(a.y_face))
			if v.normalized().dot(facing)>.88:
				if absf(v.x)>absf(v.y):directions[-1 if v.x<0 else 1]=true
				else:directions[-2 if v.y<0 else 2]=true
			if a.current_clip=="walk":speed_low=minf(speed_low,a.anim.get_playing_speed());speed_high=maxf(speed_high,a.anim.get_playing_speed())
		if i in [140,305,490,690]:
			if a.update_art(not a.is_near):lod+=1;probes.append(prop_probe(a))
		if a.current_clip=="walk" and speed_high>.75:above_half=true
		if a.guided_arrived:break
	check(a.guided_arrived and directions.size()==4 and a.get_instance_id()==id,"both clockwise and negative turns finish with the same native body "+row.id)
	check(on_floor>elapsed*.98 and max_step<.061,"on-floor continuity during signed changes in direction "+row.id)
	var visible_probes:=0
	for t:Dictionary in probes:
		max_prop=maxf(max_prop,t.max);visible_probes+=int(t.samples>0)
	check(lod==4 and max_prop<.035 and visible_probes==5,"actual prop stays on its original joint with no duplicates through LOD changes "+row.id)
	if row.category=="adult" and "--require-cadence" in OS.get_cmdline_user_args():check(above_half and speed_low>=.47 and speed_high<1.34,"adult gait adjusts to measured planar velocity "+row.id)
	print("ADULT_TURNS ",row.art," grounded=",on_floor,"/",elapsed," dirs=",directions.keys()," max_step_m=",max_step," max_prop_joint_m=",max_prop," lod_changes=",lod," prop_lods=",visible_probes," play_range=",speed_low,"..",speed_high)
	w.queue_free();await step(2)
func slopes(row:Dictionary)->void:
	var w:=Node3D.new();root.add_child(w)
	const GRADE:=.115
	ring(w,Vector3.ZERO,Vector3(28.,.35,18.),GRADE)
	await step(5)
	var from:=Vector3(-5.,-5.*GRADE,0.);var end:=Vector3(5.,5.*GRADE,0.)
	var a:=add_pedestrian(w,row,from)
	if not a:check(false,"mount native adult slope rig");w.queue_free();return
	await step(70)
	var id:=a.get_instance_id()
	for sign_i in [1,-1]:
		var target:Vector3=end if sign_i>0 else from
		a.follow_once(PackedVector3Array([target]))
		var on_floor:=0;var elapsed:=0;var slope_error:=0.;var max_step:=0.;var previous:=a.global_position;var y0:=previous.y;var prop:=prop_probe(a)
		for i in 1300:
			await physics_frame;elapsed+=1
			var q:=a.global_position;slope_error=maxf(slope_error,absf(q.y-q.x*GRADE))
			max_step=maxf(max_step,q.distance_to(previous));previous=q
			on_floor+=int(a.is_on_floor())
			if a.guided_arrived:break
		var rise:float=(previous.y-y0)*sign_i
		check(a.guided_arrived and rise>1.05 and on_floor>elapsed*.98 and max_step<.065 and slope_error<.075,"supported uphill and downhill travel "+row.id)
		check(float(prop.max)<.035 and int(prop.samples)>0 and a.get_instance_id()==id,"retains real work prop and identity on slope "+row.id)
		print("ADULT_GRADE ",row.art," signed_dir=",sign_i," grounded=",on_floor,"/",elapsed," rise_or_fall_m=",rise," slope_error_m=",slope_error," max_prop_joint_m=",prop.max," prop_samples=",prop.samples)
	w.queue_free();await step(2)
func blocked(row:Dictionary)->void:
	var w:=Node3D.new();root.add_child(w)
	ring(w,Vector3.ZERO,Vector3(18.,.30,18.),0.)
	ring(w,Vector3(0.,1.8,-3.6),Vector3(5.,1.8,.60),0.)
	var a:=add_pedestrian(w,row,Vector3.ZERO)
	if not a:check(false,"mount blocked native adult");w.queue_free();return
	a.follow_once(PackedVector3Array([Vector3(0.,0.,-7.)]))
	await step(580)
	check(not a.guided_arrived and a.global_position.z> -3.24 and a.blocked_ticks>0 and a.is_on_floor(),"physical wall still blocks the guided civilian")
	check(a.current_clip=="idle" and absf(a.anim.get_playing_speed()-1.)<.015,"measured zero travel returns blocker to neutral idle speed")
	print("ADULT_BLOCKED pos=",a.global_position," blocked_checks=",a.blocked_ticks," clip=",a.current_clip)
	w.queue_free();await step(2)
func run()->void:
	for who in ["navruz","mehrona","family_02_n01"]:
		var row:=civilian(who)
		await turns(row)
		await slopes(row)
	await turns(civilian("shirin")) # separate clinic clipboard is an authored prop
	await blocked(civilian("navruz"))
	print("ADULT_MOTION_NATIVE ",total-failures,"/",total)
	quit(0 if failures==0 else 1)
