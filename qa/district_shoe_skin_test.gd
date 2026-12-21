extends SceneTree
## Actual shipped meshes/animation, real CharacterBody floor and the production
## village street generator. Sample skin-weighted sole vertices, not capsule Y.
const Visual=preload("res://game/character_visual.gd")
const Civil=preload("res://game/people/district_actor.gd")
const Art=preload("res://game/people/people_art.gd")
const Road=preload("res://assets/yozgand_real/streets.gd")
var errs:=0
var pad:StaticBody3D
var scene:Node3D
var actors:Array=[]
var slope:=.055
var cross_edge:=false
var tolerance:=.01
var art:=Art.new()
func _initialize():call_deferred("go")
func check(v:bool,m:String):
	print("SHOES ",v," ",m);if not v:errs+=1
func _h(x:float,_z:float)->float:return slope*x
func runner()->Node3D:
	var body:=CharacterBody3D.new();var col:=CollisionShape3D.new();var shape:=CapsuleShape3D.new();shape.height=1.74;shape.radius=.285;col.shape=shape;col.position.y=.87;body.add_child(col);body.floor_snap_length=.4;scene.add_child(body)
	body.position=Vector3(-1.,1.,-5.8) if cross_edge else Vector3(-2.,1.,-.6)
	var vis:=Visual.new();vis.model_index=0;body.add_child(vis)
	return vis
# Independently derive contact points from the actual heel/toe vertex weights.
# Retain the lowest rigidly foot-weighted vertex in each 3 cm sole strip.
func markers(rig:Skeleton3D,skin:Node3D)->Array:
	var bins:={};var found:={}
	for side in ["L","R"]:found[rig.find_bone("Bip01 "+side+" Foot")]=side
	for mesh:MeshInstance3D in skin.find_children("*","MeshInstance3D",true,false):
		if not mesh.skin:continue
		for surface in mesh.mesh.get_surface_count():
			var aa:=mesh.mesh.surface_get_arrays(surface);var vs:PackedVector3Array=aa[Mesh.ARRAY_VERTEX]
			if aa[Mesh.ARRAY_BONES]==null:continue
			var bs:PackedInt32Array=aa[Mesh.ARRAY_BONES];var ws:PackedFloat32Array=aa[Mesh.ARRAY_WEIGHTS]
			var n:=bs.size()/vs.size()
			for k in vs.size():
				for j in n:
					if ws[k*n+j]<.97:continue
					var bi:=bs[k*n+j];var id:=mesh.skin.get_bind_bone(bi);var bn:=mesh.skin.get_bind_name(bi)
					if bn!=&"":id=rig.find_bone(bn)
					if not found.has(id):continue
					var local:=mesh.skin.get_bind_pose(bi)*vs[k];var rest:=rig.get_bone_global_rest(id)*local
					var bucket=Vector3i(id,floori(rest.z/.03),floori(rest.x/.035))
					if not bins.has(bucket) or rest.y<bins[bucket][2]:bins[bucket]=[id,local,rest.y]
	return bins.values()
func low(rig:Skeleton3D,points:Array)->float:
	var pose:={};var bottom:=999.
	for pair in points:
		var id:int=pair[0]
		if not pose.has(id):pose[id]=rig.global_transform*rig.get_bone_global_pose(id)
		var v:Vector3=pose[id]*pair[1];var stripe:=absf(absf(v.z)-3.16)<.052
		var road_y:=.119 if stripe else .105 if absf(v.z)<3.5 else .082 if absf(v.z)<4.35 else 0.
		bottom=minf(bottom,v.y-_h(v.x,v.z)-road_y)
	return bottom
func go():
	cross_edge="--cross" in OS.get_cmdline_user_args();tolerance=.02 if cross_edge else .01
	scene=Node3D.new();root.add_child(scene)
	pad=StaticBody3D.new();var cs:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(120,1,100);cs.shape=box;scene.add_child(pad);pad.add_child(cs);pad.rotation.z=atan(slope);cs.position.y=-.5
	var rd:=Road.new();scene.add_child(rd)
	rd.build([{"id":"regression-slope","kind":"primary","points":[[-16.,0.],[16.,0.]],"width_m":7.}],[],Callable(self,"_h"))
	var player:=runner();var pb:=player.get_parent() as CharacterBody3D
	var npc:=Civil.new();scene.add_child(npc);var path:=PackedVector3Array([Vector3(1.,.055,8.) if cross_edge else Vector3(8.,.44,.72)]);var sample:Dictionary=preload("res://game/people/roster.json").data[0]
	npc.setup(sample,"home","homeward",path,art);npc.position=Vector3(1.,1.,-5.8) if cross_edge else Vector3(-2.,1.,.72);npc.follow_once(path);npc.update_art(true)
	await physics_frame;await physics_frame
	var rig:Skeleton3D=npc.body_art.find_children("*","Skeleton3D",true,false)[0]
	var p_marks:=markers(player.skeleton,player.body);var n_marks:=markers(rig,npc.body_art)
	# SkeletonModifier3D is transient. Sample the actual draw pose from the
	# post-modification signal instead of the restored authored bone buffer.
	var drawn:=[INF,0]
	rig.skeleton_updated.connect(func():
		if is_instance_valid(npc) and npc.is_on_floor():drawn[0]=low(rig,n_marks);drawn[1]+=1
	)
	check(p_marks.size()>7 and n_marks.size()>7,"real shoe vertices measured on both rigs")
	var root_error:=0.;var pn:=0;var nn:=0;var minp:=99.;var minn:=99.;var maxp:=-99.;var maxn:=-99.;var cap_delta:=0.;var frames:=0
	for i in (280 if cross_edge else 190):
		await physics_frame
		pb.velocity=Vector3(0 if cross_edge else 1.21,-.35 if pb.is_on_floor() else -4.,1.21 if cross_edge else 0);pb.move_and_slide()
		player.update_motion(1./60.,pb.velocity,false,false,pb.is_on_floor(),PI if cross_edge else PI/2.,false)
		if i<(20 if cross_edge else 60) or not pb.is_on_floor() or not npc.is_on_floor():continue
		frames+=1
		root_error=maxf(root_error,absf(player.body.position.y-player._shoe_support.lift))
		var a:=low(player.skeleton,p_marks);var b:float=drawn[0] if drawn[1]>0 else low(rig,n_marks)
		pn+=int(a < -tolerance);nn+=int(b < -tolerance)
		minp=minf(minp,a);minn=minf(minn,b);maxp=maxf(maxp,a);maxn=maxf(maxn,b)
		cap_delta=maxf(cap_delta,maxf(absf(pb.position.y-_h(pb.position.x,0.)),absf(npc.position.y-_h(npc.position.x,0.))))
	print("SOLE_METRICS frames=",frames," player_range=",Vector2(minp,maxp)," npc_range=",Vector2(minn,maxn)," tolerance=",tolerance," failed_frames=",Vector2i(pn,nn)," capsule_gap=",cap_delta)
	check(frames>=95 and npc.distance_walked>1.5,"both actors walking over an actual sloped road")
	check(root_error<.001 and player.body.position.y>.08,"pelvis/body follows street; not merely folded knees")
	check(cap_delta<.015,"no capsule lifted to visually floating street")
	check(drawn[1]>30 and pn==0 and nn==0,"both visible soles stayed within tolerance: "+str(tolerance))
	var sample_queries:=preload("res://game/people/shoe_support.gd").new()
	var samples:=PackedFloat32Array()
	for z in [0.,3.4,3.8,5.]:
		samples.append(sample_queries.skin_y(pb,Vector3(2.,_h(2.,z),z))-_h(2.,z))
	check(absf(samples[0]-.105)<.003 and absf(samples[1]-.105)<.003 and absf(samples[2]-.082)<.003 and absf(samples[3])<.003,"rendered road → narrow shoulder → bare ground "+str(samples))
	npc.queue_free();pb.queue_free();await process_frame;scene.queue_free();await process_frame;quit(int(errs>0))
