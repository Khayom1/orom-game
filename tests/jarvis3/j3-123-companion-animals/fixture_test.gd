extends SceneTree
const Rig = preload("res://companion.gd")
var failed: Array[String]=[]
var controls: int=0
var receipt: Dictionary={}
var render_input: Dictionary={}


func ck(ok: bool,id: String) -> void:
	controls+=1
	if not ok:
		failed.append(id)


func _initialize() -> void:
	call_deferred("run")


func triangle_budget(r: Variant,lod: int,kind: String) -> Dictionary:
	var m: ArrayMesh=r.mesh_for_lod(lod)
	var bits: Array=m.surface_get_arrays(0)
	var v: PackedVector3Array=bits[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array=bits[Mesh.ARRAY_NORMAL]
	var c: PackedColorArray=bits[Mesh.ARRAY_COLOR]
	var j: PackedInt32Array=bits[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array=bits[Mesh.ARRAY_WEIGHTS]
	var ix: PackedInt32Array=bits[Mesh.ARRAY_INDEX]
	ck(m.get_surface_count()==1 and v.size()==n.size() and v.size()==c.size() and
		j.size()==4*v.size() and w.size()==j.size(),kind+" one surface and attribute cardinality")
	var all_finite:=true
	var all_unit:=true
	var joints: Dictionary={}
	for k: int in range(v.size()):
		var offset: int=4*k
		all_finite=all_finite and v[k].is_finite() and n[k].is_finite()
		all_unit=(all_unit and absf(n[k].length()-1)<.00015 and w[offset]==1.0 and w[offset+1]==0.0 and
			w[offset+2]==0.0 and w[offset+3]==0.0 and j[offset]>=0 and j[offset]<16)
		joints[j[offset]]=true
	ck(all_finite and all_unit and joints.size()==16,kind+" all sixteen joints have valid normalized vertex influence")
	var degenerate:=0
	for k: int in range(0,ix.size(),3):
		var q: Vector3=(v[ix[k+1]]-v[ix[k]]).cross(v[ix[k+2]]-v[ix[k]])
		if q.length_squared()<1e-14:
			degenerate+=1
	ck(degenerate==0 and ix.size()%3==0,kind+" no degenerate triangles")
	return {"triangles":int(ix.size()/3.0),"vertices":v.size(),"surfaces":m.get_surface_count()}


func stance_stats(r: Variant,kind: String) -> Dictionary:
	var meta: Dictionary=r.inventory()
	var period: float=meta.period_s
	var dt:=period/144.0
	var max_ankle_error:=0.0
	var max_ground_error:=0.0
	var min_swing:=9.0
	var max_swing:=0.0
	var stance_count:=0
	var swing_count:=0
	var min_feet:=4
	var unreachable:=0
	var max_slip:=0.0
	var sole_tilt:=0.0
	var prev: Dictionary={}
	var frame_valid:=true
	var sk: Skeleton3D=r.get_node("Anatomy")
	for i: int in range(289):
		frame_valid=frame_valid and r.set_visual_sample(i*dt,1.0)
		var standing:=0
		for entry: Dictionary in r.contacts():
			var p: Vector3=entry.posed
			var target: Vector3=entry.target
			max_ankle_error=maxf(max_ankle_error,p.distance_to(target))
			var bone_up:=sk.get_bone_global_pose(entry.paw).basis.y
			sole_tilt=maxf(sole_tilt,bone_up.distance_to(Vector3.UP))
			if entry.reach_clamped:
				unreachable+=1
			if entry.stance:
				stance_count+=1
				standing+=1
				max_ground_error=maxf(max_ground_error,absf(entry.sole_clearance_m))
				if prev.has(entry.id) and prev[entry.id].stance:
					# The renderer is in-place; nominal paired translation is a derived
					# portable host contract, not actual gameplay gait movement.
					var dp: Vector3=p-prev[entry.id].posed
					var dz: float=meta.nominal_walk_mps*dt
					max_slip=maxf(max_slip,(dp-Vector3(0.0,0.0,dz)).length())
			else:
				swing_count+=1
				min_swing=minf(min_swing,entry.sole_clearance_m)
				max_swing=maxf(max_swing,entry.sole_clearance_m)
			prev[entry.id]=entry
		min_feet=mini(min_feet,standing)
	ck(frame_valid and stance_count>0 and swing_count>0 and min_feet>=2,kind+" explicit two-phase supported walk")
	ck(max_ankle_error<.00002 and unreachable==0,kind+" native skeletal inverse kinematics targets reachable")
	ck(max_ground_error<.00002 and min_swing>-.00002 and max_swing>.025,kind+" planted stance and lifted swing")
	ck(max_slip<.00002 and sole_tilt<.00002,kind+" level paws and nominal-translation stance bound")
	var idle_error:=0.0
	for i: int in range(61):
		r.set_visual_sample(i/42.0,0.0)
		for e: Dictionary in r.contacts():
			idle_error=maxf(idle_error,absf(e.sole_clearance_m))
			frame_valid=frame_valid and e.stance
	ck(frame_valid and idle_error<.00002,kind+" breathing idle retains four floor anchors")
	return {"gait_samples":289,"idle_samples":61,"stance_samples":stance_count,"swing_samples":swing_count,
		"min_support_feet":min_feet,"max_ik_error_m":snappedf(max_ankle_error,.000000001),
		"max_floor_error_m":snappedf(max_ground_error,.000000001),"max_nominal_pair_stance_drift_m":snappedf(max_slip,.000000001),
		"max_paw_soletilt_chord":snappedf(sole_tilt,.000000001),"max_swing_height_m":snappedf(max_swing,.000001),
		"min_swing_height_m":snappedf(min_swing,.000000001),"max_idle_floor_error_m":snappedf(idle_error,.000000001),
		"reach_clamped_samples":unreachable}


func smooth_handoff(r: Variant, period: float, gait: float) -> float:
	var h := .000055
	var max_error := 0.0
	var phases: Array=r._legs
	for i: int in range(4):
		var marker: float=phases[i].phase
		for threshold: float in [0.0,.64]:
			var start := fposmod(threshold-marker,1.0)+1.0
			var centre := start*period
			r.set_visual_sample(centre-h,gait)
			var source: Vector3=r.contacts()[i].posed
			r.set_visual_sample(centre,gait)
			var at: Vector3=r.contacts()[i].posed
			r.set_visual_sample(centre+h,gait)
			var after: Vector3=r.contacts()[i].posed
			max_error=maxf(max_error,((at-source)-(after-at)).length()/h)
	return max_error


func run() -> void:
	for kind: String in ["dog","cat"]:
		var r: Variant=Rig.new()
		r.species=kind
		r.fixture_id="fixture:meter-"+kind
		root.add_child(r)
		var meta: Dictionary=r.inventory()
		ck(meta.ready and meta.id=="fixture:meter-"+kind and meta.bone_count==16 and meta.mesh_surfaces==1,
			kind+" coherent isolated skin root")
		var sk: Skeleton3D=r.get_node("Anatomy")
		var view: MeshInstance3D=r.get_node("OneSurface")
		ck(view.get_node(view.skeleton)==sk and view.skin.get_bind_count()==16,kind+" native skin attached to this root only")
		var exact_binds:=true
		for bind: int in range(view.skin.get_bind_count()):
			var bone: int=view.skin.get_bind_bone(bind)
			if bone<0:
				bone=sk.find_bone(view.skin.get_bind_name(bind))
			if bone<0 or bone>=16:
				exact_binds=false
			else:
				var applied: Transform3D = sk.get_bone_global_rest(bone)*view.skin.get_bind_pose(bind)
				exact_binds=exact_binds and applied.is_equal_approx(Transform3D.IDENTITY)
		ck(exact_binds,kind+" exact native inverse-rest skin bindings")
		ck(r.find_children("*","CollisionObject3D",true,false).is_empty() and not r.is_processing(),
			kind+" no collision or autonomous process")
		var a:=triangle_budget(r,0,kind+" near")
		var b:=triangle_budget(r,1,kind+" far")
		ck(a.triangles<2200 and b.triangles<.66*a.triangles,kind+" source mobile mesh budgets")
		var pose:=stance_stats(r,kind)
		var handoff := smooth_handoff(r,meta.period_s,.88)
		ck(handoff<.004,kind+" foot velocity continuous at stance/swing boundaries")
		pose.max_stance_swing_velocity_handoff_mps=snappedf(handoff,.000001)
		r.set_visual_sample(.37,1.0)
		var contact: Array=r.contacts()
		ck(r.set_visual_lod(1) and r.contacts()==contact and r.inventory().lod==1,
			kind+" LOD switch reuses exact identical live joints")
		ck(not r.set_visual_lod(2) and not r.set_visual_sample(INF,.5) and not r.set_visual_sample(.45,1.1) and
			r.contacts()==contact and r.inventory().lod==1,kind+" bad calls leave visual pose intact")
		var near_rest: AABB=r.mesh_for_lod(0).get_aabb()
		var far_rest: AABB=r.mesh_for_lod(1).get_aabb()
		ck((near_rest.size-far_rest.size).length()<.09 and near_rest.size.z>near_rest.size.x,
			kind+" matched LOD silhouette bounds in metres")
		var h: float=near_rest.end.y
		var l: float=near_rest.size.z
		if kind=="dog":
			ck(.66<h and h<.9 and 1.0<l and l<1.45,kind+" medium-dog metric silhouette")
		else:
			ck(.37<h and h<.49 and .68<l and l<.98,kind+" small-cat metric silhouette")
		r.set_visual_lod(0)
		r.set_visual_sample(.23,1.0)
		render_input[kind+"_walk"]=r.export_skinned_preview()
		r.set_visual_sample(.0,.0)
		render_input[kind+"_idle"]=r.export_skinned_preview()
		r.set_visual_lod(1)
		render_input[kind+"_far_idle"]=r.export_skinned_preview()
		receipt[kind]={"rig":meta,"near":a,"far":b,"contact":pose,
			"near_height_m":snappedf(h,.0001),"near_length_m":snappedf(l,.0001),
			"near_width_m":snappedf(near_rest.size.x,.0001)}
		r.free()
	var no_ai: Variant=Rig.new()
	no_ai.species="cattle"
	root.add_child(no_ai)
	ck(not no_ai.inventory().ready and no_ai.inventory().error=="unknown_visual_species" and no_ai.get_child_count()==0,
		"unknown species fail before any setup")
	no_ai.free()
	for lod: int in [-1,2,7,2147483647]:
		var invalid: Variant=Rig.new()
		invalid.starting_lod=lod
		root.add_child(invalid)
		var state: Dictionary=invalid.inventory()
		ck(not state.ready and state.error=="invalid_starting_lod" and state.mesh_surfaces==0 and
			state.bone_count==0 and invalid.get_child_count()==0 and invalid.contacts().is_empty() and
			not invalid.set_visual_sample(0.0,0.0) and not invalid.set_visual_lod(0),
			"hostile startup LOD safe hold "+str(lod))
		invalid.free()
	for id: String in ["fixture:","fixture:/dog","fixture:dog/cat","fixture:dog"+String.chr(10)+"cat","fixture: dog",
		"fixture:.dog","fixture:ҳайвон","fixture:"+"x".repeat(57),"live:dog"]:
		var invalid: Variant=Rig.new()
		invalid.fixture_id=id
		root.add_child(invalid)
		var state: Dictionary=invalid.inventory()
		ck(not state.ready and state.error=="invalid_visual_fixture_identity" and state.id=="" and
			state.mesh_surfaces==0 and invalid.get_child_count()==0,
			"hostile starting identity no authority "+id.c_escape())
		invalid.free()
	var far_start: Variant=Rig.new()
	far_start.starting_lod=1
	far_start.fixture_id="fixture:far_start:1"
	root.add_child(far_start)
	ck(far_start.inventory().ready and far_start.inventory().lod==1 and far_start.inventory().mesh_surfaces==1 and
		far_start.get_node("OneSurface").mesh==far_start.mesh_for_lod(1),"positive far startup and canonical fixture id")
	far_start.free()
	if not OS.get_cmdline_user_args().is_empty():
		var f := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
		if f==null:
			failed.append("no preview output")
		else:
			f.store_string(JSON.stringify(render_input))
			f.close()
	receipt.controls=controls
	receipt.failures=failed
	print("COMPANION_RESULT "+JSON.stringify(receipt))
	quit(0 if failed.is_empty() else 1)
