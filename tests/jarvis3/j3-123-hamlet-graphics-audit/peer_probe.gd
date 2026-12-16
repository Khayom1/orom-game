extends SceneTree
## Independent route oracle and render-budget negatives on hydrated A1.
const Gate = preload("res://budget_scan.gd")
const A1 = preload("res://hamlet.tscn")
var checks := 0
var failures: Array[String] = []
var tests := {}

func _initialize() -> void:
	call_deferred("run")

func require(condition: bool, text: String) -> void:
	checks+=1
	if not condition:
		failures.append(text)

func fresh(lights := true, shadows := true, camera := true, collision := false) -> Node3D:
	var view := SubViewport.new()
	view.size=Vector2i(1152,700)
	view.own_world_3d=true
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var result: Node3D=A1.instantiate()
	result.fixture_id="fixture:peer-graphics"
	result.preview_lighting=lights
	result.preview_shadows=shadows
	result.preview_camera=camera
	result.collision_proxies=collision
	view.add_child(result)
	return result

func dispose(stage: Node3D) -> void:
	var view := stage.get_parent()
	root.remove_child(view)
	view.free()

func has_prefix(rows: Array, text: String) -> bool:
	for raw in rows:
		if String(raw).begins_with(text):
			return true
	return false

func reject(stage: Node3D, id: String, expected: String, p: Dictionary = Gate.DEFAULT) -> void:
	var row := Gate.measure(stage,p)
	require(not row.accepted and has_prefix(row.errors,expected),"negative not refused with correct error "+id+": "+str(row))
	tests[id]=row.errors

func node_mask(stage: Node3D) -> String:
	var s := ""
	for id in Gate.ROCKS:
		var holder := stage.get_node(NodePath(id))
		var a := (holder.get_node("Near") as Node3D).is_visible_in_tree()
		var b := (holder.get_node("Far") as Node3D).is_visible_in_tree()
		s+="X" if a==b else ("N" if a else "F")
	return s

func oracle(stage: Node3D, prev: String, pos: Vector3) -> String:
	var result := ""
	for i in Gate.ROCKS.size():
		var anchor: Node3D=stage.get_node(NodePath(Gate.ROCKS[i]))
		var gap := pos - anchor.position
		var d := sqrt(gap.x*gap.x+gap.y*gap.y+gap.z*gap.z)
		var letter := prev[i]
		if d < 25.0:
			letter="N"
		elif d > 31.0:
			letter="F"
		result+=letter
	return result

func move_and_check(stage: Node3D, pos: Vector3) -> String:
	var previous := node_mask(stage)
	var expected := oracle(stage,previous,pos)
	var r: Dictionary=stage.update_visual_lod(pos)
	var mask := node_mask(stage)
	require(r.get("accepted")==true and r.get("no_collision_changed")==true,"finite oracle request not accepted")
	require(mask==expected,"LOD oracle disagrees at "+str(pos)+": "+mask+" expected "+expected)
	require(mask.count("N")==r.get("near") and mask.count("F")==r.get("far"),"reported counts disagree with actual pair nodes")
	require(mask.length()==9 and not "X" in mask,"off-path LOD pair visibility turned non-exclusive")
	return mask

func lod_route() -> Dictionary:
	var stage := fresh(true,true,true,true)
	var initial := Gate.measure(stage)
	require(initial.accepted,"default hydrated scene refused: "+str(initial.errors))
	require(initial.counts.visibility_mask=="NNNFFFFFF" and initial.counts.visible_triangles==14742,
		"default LOD state differs")
	var collision_ids: Array[int]=[]
	for shape in stage.find_children("*","StaticBody3D",true,false):
		collision_ids.append(shape.get_instance_id())
	require(collision_ids.size()==4,"opt-in collision precondition")
	var h := {}
	var maximum := 0
	var minimum := 9
	var max_pos := Vector3.ZERO
	var transitions := 0
	var phase_points: Array[Vector3]=[]
	# First drive all available LOD slots far. Then traverse alternating lanes.
	phase_points.append(Vector3(240.0,2.0,240.0))
	for row in range(15):
		for slot in range(15):
			var column := slot if row%2==0 else 14-slot
			phase_points.append(Vector3(-35.0+5.0*column,1.7,-40.0+5.0*row))
	for id in Gate.ROCKS:
		var host: Node3D=stage.get_node(NodePath(id))
		for offset in [32.25,31.25,29.25,26.25,24.75,26.25,29.25,31.25]:
			phase_points.append(host.position+Vector3(0.0,offset,0.0))
	var old_mask := node_mask(stage)
	for p in phase_points:
		var mask := move_and_check(stage,p)
		h[mask]=true
		for i in range(9):
			transitions+=int(mask[i]!=old_mask[i])
		old_mask=mask
		var k := mask.count("N")
		minimum=mini(minimum,k)
		if k>maximum:
			maximum=k
			max_pos=p
	var invalid : Array[Vector3]=[Vector3(NAN,0,0),Vector3(INF,0,0),Vector3(10000,0,0)]
	var before := node_mask(stage)
	for p in invalid:
		var bad: Dictionary=stage.update_visual_lod(p)
		require(not bad.get("accepted",true) and node_mask(stage)==before,"invalid observer changed scene state")
	# Rebuild selected maximum from actual sweep history, not a jump across hysteresis.
	var survey := fresh()
	for p in phase_points:
		var got: Dictionary=survey.update_visual_lod(p)
		if p==max_pos:
			require(int(got.get("near",-1))==maximum,"sweep maximum was not replayable")
			break
	var at_peak := Gate.measure(survey)
	var after_ids: Array[int]=[]
	for shape in stage.find_children("*","StaticBody3D",true,false):
		after_ids.append(shape.get_instance_id())
	require(collision_ids==after_ids,"observer route changed actual proxy identities")
	require(at_peak.accepted and at_peak.counts.visible_triangles==14556+62*maximum,"max observed slice refused")
	var far := move_and_check(survey,Vector3(240.0,2.0,240.0))
	var all_far := Gate.measure(survey)
	require(all_far.accepted and far=="FFFFFFFFF" and all_far.counts.visible_triangles==14556,"all-far slice miscount")
	# Conservative impossible-to-exceed content ceiling, not a claim this
	# observer can force all anchors near at once.
	var result := {"initial":initial.counts,"route_samples":phase_points.size(),"distinct_accepted_lod_masks":h.size(),
		"near_range":[minimum,maximum],"pair_switches":transitions,
		"peak_observer_local":[max_pos.x,max_pos.y,max_pos.z],"observed_peak":at_peak.counts,
		"all_far":all_far.counts,"resident_triangle_ceiling":15366,"analytic_visible_triangle_ceiling":15114,
		"switch_work_upper_bound_pairs_per_public_call":9,"actual_collision_proxy_ids_unchanged":true,"nonfinite_and_oob_refused":3}
	dispose(stage)
	dispose(survey)
	return result

func negatives() -> void:
	var stage := fresh()
	var lower := Gate.DEFAULT.duplicate()
	lower.visible_triangles=14741
	reject(stage,"strict_triangle_cap","BUDGET_EXCEEDED:visible_triangles",lower)
	lower=Gate.DEFAULT.duplicate()
	lower.shadow_map_edge_px=512
	reject(stage,"strict_shadow_budget","BUDGET_EXCEEDED:shadow_map_edge_px",lower)
	lower=Gate.DEFAULT.duplicate()
	lower.visible_triangles=15115
	reject(stage,"loosened_policy","POLICY_INVALID_OR_LOOSENED",lower)
	lower=Gate.DEFAULT.duplicate()
	lower.resident_surfaces=31.5
	reject(stage,"fractional_policy","POLICY_INVALID_OR_LOOSENED",lower)
	lower=Gate.DEFAULT.duplicate()
	lower.erase("material_texture_resources")
	reject(stage,"incomplete_policy","POLICY_INVALID_OR_LOOSENED",lower)
	var n := stage.get_node("WestOutcrop/Near") as Node3D
	var f := stage.get_node("WestOutcrop/Far") as Node3D
	f.visible=true
	reject(stage,"double_lod_shown","LOD_VISIBILITY_NOT_EXCLUSIVE")
	n.visible=false
	f.visible=false
	reject(stage,"double_lod_hidden","LOD_VISIBILITY_NOT_EXCLUSIVE")
	n.visible=true
	f.visible=false
	var anchor := f.get_parent()
	anchor.remove_child(f)
	reject(stage,"removed_hidden_lod","LOD_PAIR_INCOMPLETE")
	anchor.add_child(f)
	var required := stage.get_node("WestPallet") as Node3D
	required.hide()
	reject(stage,"missing_required_visibility","REQUIRED_VISIBLE_SLOT_HIDDEN")
	required.show()
	var mesh := Gate._mesh_nodes(stage.get_node("HouseWest"))[0] as MeshInstance3D
	var patch := StandardMaterial3D.new()
	var image := Image.create_empty(2,2,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	patch.albedo_texture=ImageTexture.create_from_image(image)
	mesh.material_override=patch
	reject(stage,"material_texture_injection","BUDGET_EXCEEDED:material_texture_resources")
	patch.albedo_texture=null
	patch.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	reject(stage,"material_transparency_injection","NONOPAQUE_MATERIAL")
	patch.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
	patch.next_pass=StandardMaterial3D.new()
	reject(stage,"material_secondary_draw_pass","UNBUDGETED_MATERIAL_NEXT_PASS")
	mesh.material_override=null
	mesh.material_overlay=StandardMaterial3D.new()
	reject(stage,"material_additional_overlay","UNBUDGETED_MATERIAL_OVERLAY")
	mesh.material_overlay=null
	var rendered_other := MultiMeshInstance3D.new()
	stage.add_child(rendered_other)
	reject(stage,"unbudgeted_multimesh_node","UNBUDGETED_VISUAL_INSTANCE_TYPE")
	stage.remove_child(rendered_other)
	rendered_other.free()
	var added := OmniLight3D.new()
	stage.add_child(added)
	reject(stage,"unexpected_additional_light","BUDGET_EXCEEDED:light_count")
	stage.remove_child(added)
	added.free()
	var config := "rendering/lights_and_shadows/directional_shadow/size"
	var old: Variant = ProjectSettings.get_setting(config)
	ProjectSettings.set_setting(config,2048)
	reject(stage,"oversize_shadow_map","BUDGET_EXCEEDED:shadow_map_edge_px")
	ProjectSettings.set_setting(config,old)
	var sun := stage.get_node("FixtureKey") as DirectionalLight3D
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	reject(stage,"shadow_cascade_work_growth","UNEXPECTED_SHADOW_CASCADE_MODE")
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
	var env: WorldEnvironment=stage.get_node("FixtureEnvironment")
	env.environment.glow_enabled=true
	reject(stage,"extra_post_pass","UNEXPECTED_ENVIRONMENT_PASS")
	env.environment.glow_enabled=false
	env.environment.background_mode=Environment.BG_SKY
	env.environment.sky=Sky.new()
	reject(stage,"unbudgeted_sky_pass","UNBUDGETED_SKY_OR_ENVIRONMENT_TEXTURE")
	env.environment.sky=null
	env.environment.background_mode=Environment.BG_COLOR
	require(Gate.measure(stage).accepted,"healthy source not restored after negative mutations")
	dispose(stage)

func run() -> void:
	if "--expect-missing" in OS.get_cmdline_user_args():
		var missing := fresh()
		var stopped := Gate.measure(missing)
		require(not stopped.accepted and "FIXTURE_BUILD_INCOMPLETE" in stopped.errors and
			has_prefix(stopped.errors,"LOD_PAIR_INCOMPLETE:"),"missing exact hidden asset passed")
		require(not missing.update_visual_lod(Vector3.ZERO).get("accepted",true),
			"incomplete producer accepted a public LOD update")
		print("J3_HAMLET_MISSING "+JSON.stringify({"errors":stopped.errors,"publisher_interface":missing.interface_status(),
			"checks":checks,"failures":failures}))
		dispose(missing)
		quit(0 if failures.is_empty() else 1)
		return
	var data := lod_route()
	var optional := fresh(false,false,false)
	var quiet := Gate.measure(optional,Gate.DEFAULT,false,false,false)
	require(quiet.accepted and quiet.counts.light_count==0 and quiet.counts.shadow_caster_meshes==0 and quiet.counts.camera_count==0,
		"all optional rendering aids should disable separately from visibility budgets")
	dispose(optional)
	var zero_shadow := fresh(true,false,true)
	var no_shadow := Gate.measure(zero_shadow,Gate.DEFAULT,true,false,true)
	require(no_shadow.accepted and no_shadow.counts.light_count==1 and no_shadow.counts.shadow_caster_triangles==0,
		"directional light without shadow must obey caster budget")
	dispose(zero_shadow)
	negatives()
	print("J3_HAMLET_PEER "+JSON.stringify({"checks":checks,"failures":failures,"negative_controls":tests,
		"native_engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),
		"route":data,"optional_render_aids_disabled":quiet.counts,"directional_nonshadow":no_shadow.counts,
		"scope":"actual hydrated A1 tree mesh/material/tris/shadow and conservative frustum operations; no renderer, memory, fps"}))
	quit(0 if failures.is_empty() else 1)
