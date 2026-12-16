extends SceneTree
const Terrain = preload("res://terrain.gd")
const Hamlet = preload("res://hamlet.tscn")
var failures: Array[String] = []
var count := 0
var figures: Dictionary = {}


func ck(passed: bool,name: String) -> void:
	count+=1
	if not passed:
		failures.append(name)


func _initialize() -> void:
	call_deferred("run")


func finite(value: Vector3) -> bool:
	return value.is_finite() and absf(value.length()-1.0)<.00001


func ray(world: World3D, x: float, z: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x,39,z),Vector3(x,-35,z),1)
	return world.direct_space_state.intersect_ray(q)


func source_audit() -> void:
	var a := Terrain.tile_arrays(0,Terrain.SPLIT_ROW)
	var b := Terrain.tile_arrays(Terrain.SPLIT_ROW,Terrain.GRID_ROWS)
	var width: int = Terrain.offset_samples().size()
	var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
	var an: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bn: PackedVector3Array = b[Mesh.ARRAY_NORMAL]
	var ac: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var bc: PackedColorArray = b[Mesh.ARRAY_COLOR]
	var max_delta: float = 0.0
	for i: int in range(width):
		max_delta=maxf(max_delta,av[av.size()-width+i].distance_to(bv[i]))
		ck(av[av.size()-width+i]==bv[i],"seam_position_%d"%i)
		ck(an[an.size()-width+i]==bn[i],"seam_normal_%d"%i)
		ck(ac[ac.size()-width+i]==bc[i],"seam_tint_%d"%i)
	figures.seam_vertices=width
	figures.max_shared_seam_delta_m=max_delta
	var triangles: int = 0
	var min_area2: float = 999.0
	var bad_winding := 0
	var ok_norm := true
	var y_min := 999.0
	var y_max := -999.0
	for tile: Array in [a,b]:
		var ix: PackedInt32Array=tile[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array=tile[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array=tile[Mesh.ARRAY_NORMAL]
		for k: int in range(0,ix.size(),3):
			var cross: Vector3 = (verts[ix[k+1]]-verts[ix[k]]).cross(verts[ix[k+2]]-verts[ix[k]])
			min_area2=minf(min_area2,cross.length())
			if cross.y>=0.0:
				bad_winding+=1
		triangles+=int(ix.size()/3.0)
		for n: Vector3 in norms:
			ok_norm=ok_norm and finite(n) and n.y>.11
		for p: Vector3 in verts:
			y_min=minf(y_min,p.y)
			y_max=maxf(y_max,p.y)
	ck(min_area2>.10 and bad_winding==0 and ok_norm,"finite_correct_top_winding_non_degenerate")
	ck(triangles<=13500,"terrain_triangle_scope_budget")
	figures.terrain_triangles=triangles
	figures.minimum_triangle_double_area_m2=snappedf(min_area2,.000001)
	figures.terrain_elevation_span_m=[snappedf(y_min,.001),snappedf(y_max,.001)]

	var road_grade := 0.0
	var lane_grade := 0.0
	var shoulder_grade := 0.0
	var road_kink := 0.0
	var max_tint_delta := 0.0
	const D=0.02
	for i: int in range(-160,125):
		var z: float = float(i)*.22
		var cx := Terrain.road_center(z)
		var v0 := Terrain.height_at(cx,z)
		var v1 := Terrain.height_at(Terrain.road_center(z+D),z+D)
		road_grade=maxf(road_grade,absf(v1-v0)/D)
		for side: float in [-1.,1.]:
			lane_grade=maxf(lane_grade,absf(Terrain.height_at(cx+side*2.0,z)-Terrain.height_at(cx+side*2.2,z))/.2)
			shoulder_grade=maxf(shoulder_grade,absf(Terrain.height_at(cx+side*2.3,z)-Terrain.height_at(cx+side*2.8,z))/.5)
			for edge: float in [Terrain.HALF_LANE,Terrain.HALF_SHOULDER,Terrain.HALF_ROW]:
				road_kink=maxf(road_kink,absf(Terrain.height_at(cx+side*(edge-.001),z)-
					Terrain.height_at(cx+side*(edge+.001),z)))
				var c0 := Terrain.material_color(cx+side*(edge-.001),z)
				var c1 := Terrain.material_color(cx+side*(edge+.001),z)
				max_tint_delta=maxf(max_tint_delta,maxf(absf(c0.r-c1.r),maxf(absf(c0.g-c1.g),absf(c0.b-c1.b))))
	ck(road_grade<.067 and lane_grade<.020 and shoulder_grade<.045,"lane_grade_and_crossfalls_in_fixture_limit")
	ck(road_kink<.001 and max_tint_delta<.004,"lane_shoulder_row_geometric_and_material_transitions")
	figures.max_center_grade_pct=snappedf(road_grade*100.0,.001)
	figures.max_lane_crossfall_pct=snappedf(lane_grade*100.0,.001)
	figures.max_shoulder_crossfall_pct=snappedf(shoulder_grade*100.0,.001)
	figures.max_border_step_in_2mm_m=snappedf(road_kink,.000001)
	figures.max_border_channel_delta_in_2mm=snappedf(max_tint_delta,.000001)

	var min_margin := 9999.0
	var max_pad_error := 0.0
	var max_spur_grade := 0.0
	for plot: Vector2 in Terrain.PLOTS:
		# Rotated courtyard bbox spans x∈[−1.97,2.26] and z∈[−2.475,2.475].
		for x: float in [-2.30,-1.1,0.0,1.1,2.30]:
			for z: float in [-2.48,-1.2,0.0,1.2,2.48]:
				var p := plot+Vector2(x,z)
				min_margin=minf(min_margin,absf(p.x-Terrain.road_center(p.y))-Terrain.HALF_ROW)
				max_pad_error=maxf(max_pad_error,absf(Terrain.height_at(p.x,p.y)-Terrain.forecourt_height(plot)))
		var start := Terrain.road_center(plot.y)+signf(plot.x)*Terrain.HALF_SHOULDER
		var finish := plot.x-signf(plot.x)*Terrain.PAD_HALF.x
		var dd := (finish-start)/55.0
		for k: int in range(55):
			var x0 := start+dd*k
			max_spur_grade=maxf(max_spur_grade,absf(Terrain.height_at(x0+dd,plot.y)-Terrain.height_at(x0,plot.y))/absf(dd))
	ck(min_margin>=Terrain.MIN_CLEARANCE_FROM_ROW and max_pad_error<=.00001,"outside_row_level_imported_house_clearance")
	ck(max_spur_grade<.19,"bounded_spur_centerline_grade")
	figures.house_fixture_min_row_margin_m=snappedf(min_margin,.0001)
	figures.max_foundation_pad_vertical_error_m=max_pad_error
	figures.max_spur_centerline_grade_pct=snappedf(max_spur_grade*100.0,.001)


func placed_geometry_audit(scene: Node3D) -> void:
	var worst := 9999.0
	var anchor_name := ""
	var count_surfaces := 0
	var count_triangles := 0
	for n: Node in scene.find_children("*","MeshInstance3D",true,false):
		var m := n as MeshInstance3D
		if m.mesh==null:
			continue
		var geographic_tile := m.get_parent()==scene and String(m.name).begins_with("Terrain")
		for j: int in range(m.mesh.get_surface_count()):
			var a := m.mesh.surface_get_arrays(j)
			var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var ix: Variant = a[Mesh.ARRAY_INDEX]
			if m.is_visible_in_tree():
				count_surfaces+=1
				count_triangles+=int((ix.size() if ix is PackedInt32Array and not ix.is_empty() else vertices.size())/3.0)
			if geographic_tile:
				continue
			# Sweep actual transformed vertices for both LODs, including hidden meshes.
			for v: Vector3 in vertices:
				var q := scene.to_local(m.to_global(v))
				var margin := absf(q.x-Terrain.road_center(q.z))-Terrain.HALF_ROW
				if margin<worst:
					worst=margin
					anchor_name=String(m.get_path().get_concatenated_names())
	ck(count_surfaces<=25 and count_triangles<15100,"bounded_initial_visible_terrain_and_prop_surfaces")
	ck(worst>.45,"inherited_mesh_vertex_right_of_way_margin_"+anchor_name)
	figures.min_imported_mesh_vertex_right_of_way_margin_m=snappedf(worst,.0001)
	figures.initial_visible_surfaces=count_surfaces
	figures.initial_visible_triangles=count_triangles


func bits(a: Dictionary) -> bool:
	return a.ready and not a.owner_world_placement and not a.vehicle_or_npc_enrollment


func run() -> void:
	source_audit()
	var vis: Variant = Hamlet.instantiate()
	vis.fixture_id="fixture:standalone-a"
	root.add_child(vis)
	var proxy: Variant = Hamlet.instantiate()
	proxy.fixture_id="fixture:standalone-b"
	proxy.position.x=87.0
	proxy.collision_proxies=true
	proxy.preview_lighting=false
	proxy.preview_camera=false
	root.add_child(proxy)
	var sa: Dictionary = vis.interface_status()
	var sp: Dictionary = proxy.interface_status()
	placed_geometry_audit(vis)
	var denied: Variant = Hamlet.instantiate()
	denied.fixture_id="fixture:../not-a-local-id"
	denied.collision_proxies=true
	root.add_child(denied)
	ck(denied.interface_status().error=="invalid_fixture_identity" and denied.get_child_count()==0,"invalid_identity_stops_scene_before_build")
	denied.free()
	vis.fixture_id="fixture:attempted-rename"
	vis.collision_proxies=true
	ck(vis.interface_status().fixture==sa.fixture and vis.interface_status().proxy_count==0,"config_read_once_stable_scope_and_proxy_boundary")
	vis.collision_proxies=false
	ck(bits(sa) and bits(sp),"hydrated_roots_ready_"+str(sa.error)+"_"+str(sp.error))
	ck(sa.fixture!=sp.fixture and vis.get_instance_id()!=proxy.get_instance_id() and
		vis.get_meta("fictional_local_origin")!=proxy.get_meta("fictional_local_origin"),"disjoint_instance_identity")
	ck(sa.tile_count==2 and sp.tile_count==2 and sa.rock_pair_count==9 and sa.placement_count==21,"exact_instanced_scene_inventory")
	ck(sa.proxy_count==0 and sp.proxy_count==4,"explicit_collision_interface")
	ck(vis.get_node_or_null("FixtureKey") is DirectionalLight3D and
		vis.find_children("*","Light3D",true,false).size()==1 and
		proxy.find_children("*","Light3D",true,false).is_empty(),"one_preview_directional_light_opt_out")
	ck(vis.get_node("FixtureKey").directional_shadow_mode==DirectionalLight3D.SHADOW_ORTHOGONAL and
		ProjectSettings.get_setting("rendering/lights_and_shadows/directional_shadow/size")==1024,"explicit_shadow_budget")
	var solids: Array = proxy.find_children("*","StaticBody3D",true,false)
	ck(solids.size()==4 and proxy.get_node("HouseWestExteriorOnlyProxy").get_meta("visual_exterior_not_enterable"),"exterior_only_proxy")
	var rock: Node3D = vis.get_node("WestOutcrop")
	var near_piece: Node3D = rock.get_node("Near")
	var far_piece: Node3D = rock.get_node("Far")
	var mid := rock.position+Vector3(0,0,28)
	var close := rock.position+Vector3(0,0,24)
	var beyond := rock.position+Vector3(0,0,32)
	var lod: Dictionary=vis.update_visual_lod(beyond)
	ck(lod.accepted and not near_piece.visible and far_piece.visible,"lod_goes_far")
	vis.update_visual_lod(mid)
	ck(not near_piece.visible and far_piece.visible,"lod_keeps_far_in_hysteresis")
	vis.update_visual_lod(close)
	ck(near_piece.visible and not far_piece.visible,"lod_returns_near")
	vis.update_visual_lod(mid)
	ck(near_piece.visible and not far_piece.visible,"lod_keeps_near_in_hysteresis")
	ck(not vis.update_visual_lod(Vector3(INF,0,0)).accepted,"lod_rejects_nonfinite")
	ck(vis.describe_local(Vector2(INF,0)).status=="outside" and vis.describe_local(Vector2(140,0)).status=="outside","query_bounded")
	ck(vis.describe_local(Vector2(0,0)).band=="lane" and vis.describe_local(Vector2(2.5,0)).band=="shoulder" and
		vis.describe_local(Vector2(3.8,0)).band=="right_of_way","query_band_contract")
	await physics_frame
	await physics_frame
	var world: World3D = root.world_3d
	var maximum := 0.0
	for z: float in [-22.4,-11.2,-.20,-.01,0.0,.01,.2,7.2,14.4,24.0]:
		for d: float in [-3.8,-2.4,0.0,2.4,3.8]:
			var x := Terrain.road_center(z)+d
			var result := ray(world,x+87.0,z)
			ck(not result.is_empty(),"native_support_ray_%.2f_%.2f"%[z,d])
			if not result.is_empty():
				maximum=maxf(maximum,absf(result.position.y-Terrain.height_at(x,z)))
				ck(result.normal.y>.8 and result.collider.get_meta("fixture_geometry_only"),"native_local_surface_%.2f_%.2f"%[z,d])
	ck(maximum<.022,"native_mesh_vs_analytic_height_bound")
	ck(ray(world,0.0,0.0).is_empty(),"visual_default_never_leaks_collision")
	ck(not ray(world,87.0,0.0).is_empty(),"shifted_opt_in_construct_coherent")
	figures.max_native_surface_vs_analytic_error_m=snappedf(maximum,.000001)
	figures.ray_samples=50
	figures.controls=count
	figures.failures=failures
	figures.visual=sa
	figures.opt_in=sp
	figures.light_budget=1
	figures.max_shadow_texture_px=1024
	if not OS.get_cmdline_user_args().is_empty():
		var f := FileAccess.open(OS.get_cmdline_user_args()[0],FileAccess.WRITE)
		if f==null:
			failures.append("cannot_export_visual_fixture")
		else:
			f.store_string(JSON.stringify(vis.export_visual_fixture()))
			f.close()
	print("HAMLET_RESULT "+JSON.stringify(figures))
	vis.free()
	proxy.free()
	quit(0 if failures.is_empty() else 1)
