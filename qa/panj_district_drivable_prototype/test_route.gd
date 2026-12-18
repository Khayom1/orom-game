extends SceneTree
## Fixture only. No production terrain/scene registered, moved or mounted.
const R=preload("res://game/rural_layout.gd")
const CELL=64.0
const RADIUS=2
const ROAD_H=3.3
const TARGET_TOLERANCE=0.10
var catalog:Dictionary={}
var loaded:Dictionary={}
var world:Node3D
var hits:int=0
var peak:int=0
var loads:int=0
var unloads:int=0
var errors:Array=[]
var scenario:Variant
var material:=StandardMaterial3D.new()
func ar(p:Vector3)->Array:return [p.x,p.y,p.z]
func v2(p:Array)->Vector2:return Vector2(p[0],p[1])
func xz(p:Vector3)->Vector2:return Vector2(p.x,p.z)
func ckey(p:Vector2)->Vector2i:
	return Vector2i(floori((p.x-R.BOUNDS.position.x)/CELL),floori((p.y-R.BOUNDS.position.y)/CELL))
func _initialize()->void:call_deferred("run")
func quad(key:Vector2i,a:Vector3,b:Vector3,c:Vector3,d:Vector3)->void:
	if not catalog.has(key):catalog[key]=PackedVector3Array()
	var tris:PackedVector3Array=catalog[key]
	tris.append_array(PackedVector3Array([a,b,c,a,c,d]))
	catalog[key]=tris
func retain(camera:Vector3)->void:
	var at:=ckey(xz(camera))
	for k:Vector2i in loaded.keys():
		if maxi(absi(k.x-at.x),absi(k.y-at.y))<=RADIUS:continue
		world.remove_child(loaded[k])
		loaded[k].queue_free()
		loaded.erase(k); unloads+=1
	for xx:int in range(at.x-RADIUS,at.x+RADIUS+1):
		for zz:int in range(at.y-RADIUS,at.y+RADIUS+1):
			var k:=Vector2i(xx,zz)
			if loaded.has(k) or not catalog.has(k):continue
			var body:=StaticBody3D.new()
			var c:=CollisionShape3D.new()
			var s:=ConcavePolygonShape3D.new()
			s.backface_collision=true
			s.set_faces(catalog[k]); c.shape=s
			body.add_child(c)
			var mesh:=ArrayMesh.new()
			var attrs:=[]; attrs.resize(Mesh.ARRAY_MAX)
			attrs[Mesh.ARRAY_VERTEX]=catalog[k]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,attrs)
			var view:=MeshInstance3D.new(); view.mesh=mesh; view.material_override=material
			body.add_child(view)
			world.add_child(body); loaded[k]=body; loads+=1
	peak=maxi(peak,loaded.size())
func raw_hit(p:Vector3)->Dictionary:
	var query:=PhysicsRayQueryParameters3D.create(p+Vector3(0,4,0),p-Vector3(0,4,0))
	return world.get_world_3d().direct_space_state.intersect_ray(query)
func check_hit(p:Vector3,label:String)->float:
	var result:=raw_hit(p)
	hits+=1
	if not result.has("position"):
		if errors.size()<12:errors.append({"label":label,"xyz":ar(p),"reason":"support_missing"})
		return INF
	var y:float=result.position.y
	var gap:=absf(p.y-y)
	if gap>0.20 and errors.size()<12:errors.append({"label":label,"xyz":ar(p),"reason":"height_seam_error","gap_m":gap})
	return gap
func flat_basis(a:Vector2,b:Vector2)->Vector2:
	var tangent:=(b-a).normalized()
	return Vector2(tangent.y,-tangent.x)
func append_segment(out:Array[Vector2],to:Vector2)->void:
	var start:Vector2=out.back()
	var n:=maxi(1,ceili(start.distance_to(to)/2.0))
	for i:int in range(1,n+1):out.append(start.lerp(to,float(i)/n))
func smooth_section(xy:Array[Vector2])->Array[Vector2]:
	var out:Array[Vector2]=[xy[0]]
	for i:int in range(1,xy.size()-1):
		var p:=xy[i]
		var trim:=minf(18.0,minf(p.distance_to(xy[i-1]),p.distance_to(xy[i+1]))*.38)
		var a:=p+(xy[i-1]-p).normalized()*trim
		var b:=p+(xy[i+1]-p).normalized()*trim
		append_segment(out,a)
		for j:int in range(1,21):
			var t:=float(j)/20.0
			out.append(a.lerp(p,t).lerp(p.lerp(b,t),t))
	append_segment(out,xy.back())
	return out
func make_ribbon(samples:Array[Vector3])->void:
	var last_l:=Vector3.ZERO;var last_r:=Vector3.ZERO
	for i:int in range(samples.size()):
		var p:=samples[i]
		var side:=flat_basis(xz(samples[maxi(0,i-1)]),xz(samples[mini(samples.size()-1,i+1)]))
		var l:=p+Vector3(side.x*ROAD_H,0,side.y*ROAD_H)
		var r:=p-Vector3(side.x*ROAD_H,0,side.y*ROAD_H)
		if i>0:
			quad(ckey((xz(samples[i-1])+xz(p))*.5),last_l,last_r,r,l)
		last_l=l;last_r=r
func local_translate(gate:Vector3,local_xz:Vector2,flow:int)->Vector3:
	# Pad axes are private to this QA layout. No village assignment.
	return gate+Vector3(local_xz.y,0,(local_xz.x+4.0)*flow)
func make_pad(gate:Vector3,b:Rect2,flow:int)->void:
	var a:=xz(local_translate(gate,b.position,flow))
	var c:=xz(local_translate(gate,b.end,flow))
	var lo:=a.min(c); var hi:=a.max(c)
	var k0:=ckey(lo); var k1:=ckey(hi)
	for xx:int in range(k0.x,k1.x+1):
		for zz:int in range(k0.y,k1.y+1):
			var rs:=Rect2(R.BOUNDS.position+Vector2(xx,zz)*CELL,Vector2.ONE*CELL)
			var clipped:=rs.intersection(Rect2(lo,hi-lo))
			if not clipped.has_area():continue
			var p:=clipped.position;var q:=clipped.end
			quad(Vector2i(xx,zz),Vector3(p.x,gate.y,p.y),Vector3(q.x,gate.y,p.y),Vector3(q.x,gate.y,q.y),Vector3(p.x,gate.y,q.y))
func get_stock_ingress(id:String,tie:Vector2)->Array[Vector2]:
	var result:Array[Vector2]=[]
	var road:Dictionary=R.BASE_ROADS[0] if id.begins_with("valley") else R.RIDGE_ROADS[0]
	var idx:=-1
	for i:int in range(road.points.size()):
		if xz(road.points[i])==tie:idx=i;break
	if idx<0:return result
	var approach:Vector2=xz(road.points[idx+1]) if id.begins_with("valley") else xz(road.points[idx-1])
	append_segment_from(result,tie+(approach-tie).normalized()*24.0,tie)
	return result
func append_segment_from(out:Array[Vector2],a:Vector2,to:Vector2)->void:
	out.append(a);append_segment(out,to)
func mixed_y(base_y:float,s:float,nominal:float,grade:float)->float:
	# Smooth transition to level near the anonymous pad; synthetic design grade.
	var flatten:=120.0
	var spot:=nominal-flatten
	if s<=spot:return base_y+s*grade
	if s>=nominal:return base_y+grade*(nominal-.5*flatten)
	var u:float=s-spot
	return base_y+grade*(spot+u-u*u/(2.0*flatten))
func option(r:Dictionary,pads:Dictionary,target:float)->Dictionary:
	var start_errors:=errors.size()
	var start_hits:=hits
	catalog.clear();loaded.clear();peak=0;loads=0;unloads=0
	world=Node3D.new(); root.add_child(world)
	var ws:=world
	var plan:Array[Vector2]=[]
	for p:Array in r.test_window_centerline_xz:plan.append(v2(p))
	var tie:=plan[0]
	var base_y:=R.walk_height(tie.x,tie.y)
	var old_len:float=r.existing_route_to_tie_3d_m
	var design:=smooth_section(plan)
	var flow:=1 if r.arm=="toward_increasing_z" else -1
	# Continue independently with a short blended bend rather than extending
	# the tiny lateral component indefinitely past the last test boundary.
	var edge:Vector2=design.back()
	var heading:Vector2=(edge-design[design.size()-2]).normalized()
	var before_edge:Vector2=edge-heading*14.0
	while design.size()>2 and design[-1].distance_to(edge)<15.0:design.pop_back()
	append_segment(design,before_edge)
	var after_edge:=edge+Vector2(0,flow)*14.0
	for i:int in range(1,21):
		var t:=float(i)/20.0
		design.append(before_edge.lerp(edge,t).lerp(edge.lerp(after_edge,t),t))
	var nominal:=target-old_len
	if scenario=="lower_road_budget":nominal-=40.0
	var grade:=.007 if flow<0 else .021
	var distance:=0.0;var hs:=0.0
	var pts:Array[Vector3]=[Vector3(tie.x,base_y,tie.y)]
	var step:=0; var max_grade:=0.0
	var grade_to_build:=nominal
	while distance+0.0001<grade_to_build:
		step+=1
		var last:Vector3=pts.back()
		var q:=design[step] if step<design.size() else xz(last)+Vector2(0,2*flow)
		var d:=xz(last).distance_to(q)
		var y:=mixed_y(base_y,hs+d,nominal-8.0,grade)
		var next:=Vector3(q.x,y,q.y)
		var length:=next.distance_to(last)
		if distance+length>grade_to_build:
			next=last.lerp(next,(grade_to_build-distance)/length)
			length=next.distance_to(last)
		var h:=xz(last).distance_to(xz(next))
		if h>0.0001:max_grade=maxf(max_grade,absf(next.y-last.y)/h)
		hs+=h;distance+=length;pts.append(next)
		if step>3000:break
	var complete_len:=distance+old_len
	if absf(complete_len-target)>TARGET_TOLERANCE:
		errors.append({"label":"3km","reason":"wrong_path_length","route_m":complete_len})
	var gate:Vector3=pts.back()
	var verts:Array[Vector3]=[]
	var ingress:=get_stock_ingress(r.id,tie)
	if ingress.size()<2:errors.append({"label":"tie","reason":"not_authored_ingress"})
	for p:Vector2 in ingress:
		if p.distance_to(tie)<.001:continue
		verts.append(Vector3(p.x,R.walk_height(p.x,p.y),p.y))
	verts.append_array(pts)
	var ribbon_geometry:Array[Vector3]=verts.duplicate()
	if verts.size()>1:
		# Extend the reconstructed stock inlet by a 2 m guard strip so the
		# 24 m approach probe does not coincide with the open polygon edge.
		var cap:Vector2=xz(verts[0])+(xz(verts[0])-xz(verts[1])).normalized()*2.0
		ribbon_geometry.push_front(Vector3(cap.x,R.walk_height(cap.x,cap.y),cap.y))
	make_ribbon(ribbon_geometry)
	var reservation:=Rect2()
	for v:Dictionary in pads.values():
		var z:Array=v.reservation_local_m
		var hull:=Rect2(v2(z.slice(0,2)),v2(z.slice(2))-v2(z.slice(0,2)))
		reservation=reservation.merge(hull) if reservation.has_area() else hull
	make_pad(gate,reservation,flow)
	var total:=catalog.size()
	var triangles:=0
	for k:Vector2i in catalog.keys():triangles+=catalog[k].size()/3
	var road_i:=roundi(pts.size()*.53)
	if scenario=="omit_road_cell":catalog.erase(ckey(xz(pts[road_i])))
	if scenario=="omit_pad_cell":catalog.erase(ckey(xz(local_translate(gate,Vector2(115,54),flow))))
	var gap:=0.0
	# Walk the streamer both directions at every 8 m station; inspect three
	# support probes. Source road is only exercised within 24 m of the tie.
	for direction:int in [1,-1]:
		for offset:int in range(0,verts.size(),4):
			var i:=offset if direction>0 else verts.size()-1-offset
			var p:=verts[i]
			retain(p)
			await physics_frame
			var norm:=flat_basis(xz(verts[maxi(0,i-1)]),xz(verts[mini(verts.size()-1,i+1)]))
			for side:float in [-2.4,0.,2.4]:
				var g:=check_hit(p+Vector3(side*norm.x,0,side*norm.y),"road_stream")
				if is_finite(g):gap=maxf(gap,g)
	var pad_probes:=0
	for v:Dictionary in pads.values():
		var z:Array=v.reservation_local_m
		var lo:=v2(z.slice(0,2));var hi:=v2(z.slice(2))
		var grid:Array[Vector2]=[]
		var nx:=ceili((hi.x-lo.x)/16.0);var nz:=ceili((hi.y-lo.y)/16.0)
		for i:int in nx:
			for j:int in nz:
				grid.append(lo.lerp(Vector2(hi.x,lo.y),(i+.5)/nx)+Vector2(0,(hi.y-lo.y)*(j+.5)/nz))
		for u:Array in v.gate_offsets:grid.append(v2(u))
		for p:Vector2 in grid:
			var w:=local_translate(gate,p,flow)
			retain(w)
			await physics_frame
			var g:=check_hit(w,"pad_grid_or_house_gate");pad_probes+=1
			if is_finite(g):gap=maxf(gap,g)
	var survey:Array[Dictionary]=[]
	var max_earth:=0.0;var max_tie_earth:=0.0;var max_tie_at:=Vector3.ZERO
	var minimum_center_work_for_10_percent_corridor:=0.0
	var lower_bound_at:=Vector3.ZERO
	var known_count:=0;var new_count:=0;var graded_need:=0;var raw_wet:=0
	var up_to:=0.0;var last_p:Vector3=pts[0]
	for j:int in range(pts.size()):
		var p:=pts[j]; up_to+=p.distance_to(last_p);last_p=p
		var k:=xz(p)
		var side:=flat_basis(xz(pts[maxi(0,j-1)]),xz(pts[mini(pts.size()-1,j+1)]))
		for m:float in [-ROAD_H,0.,ROAD_H]:
			var probe:=k+side*m
			if not R.BOUNDS.has_point(probe):
				new_count+=1;continue
			known_count+=1
			var f:=R.height(probe.x,probe.y)
			var wet:=R.water_height(probe.x,probe.y)
			if is_finite(wet) and f<wet+.12:raw_wet+=1
			var mismatch:=absf(p.y-f)
			if mismatch>.25:graded_need+=1
			if mismatch>max_earth:max_earth=mismatch
			if m==0.0 and up_to<=24.0:
				var min_change:=maxf(0.0,absf(f-base_y)-.10*up_to)
				if min_change>minimum_center_work_for_10_percent_corridor:
					minimum_center_work_for_10_percent_corridor=min_change;lower_bound_at=Vector3(probe.x,f,probe.y)
			if up_to<=24.0 and mismatch>max_tie_earth:
				max_tie_earth=mismatch;max_tie_at=Vector3(probe.x,p.y,probe.y)
		if j==0 or j==pts.size()-1 or j%32==0:
			var measured:Variant=R.height(p.x,p.z) if R.BOUNDS.has_point(xz(p)) else null
			survey.append({"station_from_tie_m":up_to,"engineered_y":p.y,"native_raw_terrain_y_if_in_bounds":measured})
	if peak>25 or max_grade>.04:errors.append({"label":"bounded_fixture","reason":"stream_or_grade_budget_exceeded"})
	var result:={
		"id":r.id,"engineering_geometry_only":true,"support_pass_in_isolated_fixture":start_errors==errors.size(),
		"actual_join_native_production":"HOLD_NO_CUT_FILL_APPROVAL_OR_LIVE_COLLISION_TEST",
		"existing_3d_m_from_civic_origin":old_len,"isolated_extension_3d_m":distance,"combined_civic_to_anonymous_gate_3d_m":complete_len,
		"synthetic_max_centerline_grade_percent":max_grade*100.0,
		"recorded_tie_in_native_height_y":base_y,"stock_ingress_reconstructed_m":24.0,
		"native_samples_count":known_count,"unknown_outside_region_samples_not_read":new_count,
		"existing_ground_wet_probes":raw_wet,"native_samples_requiring_grade_work_over_quarter_m":graded_need,
		"max_synthetic_surface_difference_from_native_ground_m":max_earth,
		"near_tie_first_24m_native_earthwork_max_m":max_tie_earth,"near_tie_worst_mismatch_probe_xyz":ar(max_tie_at),
		"near_tie_min_center_work_m_for_same_alignment_and_10_percent_grade":minimum_center_work_for_10_percent_corridor,
		"near_tie_min_center_work_raw_probe_xyz":ar(lower_bound_at),
		"profile":survey,"synthetic_pad_test_plane_width_depth_m":[reservation.size.x,reservation.size.y],
		"pad_grid_and_all_40_gate_support_probes":pad_probes,"physics_support_probes":hits-start_hits,
		"largest_observed_support_height_error_m":gap,"total_catalogued_64m_cells":total,
		"peak_loaded_mesh_collision_cells":peak,"loads":loads,"unloads":unloads,"triangle_count":triangles,
		"outside_dryness_known":false,"outside_geographic_grade_known":false,"village_assignment":null}
	root.remove_child(ws);ws.queue_free()
	await physics_frame
	return result
func run()->void:
	var dat:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://fixture.json"))
	scenario=dat.negative
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color=Color(0.26,0.23,0.18)
	var rows:Array=[]
	for r:Dictionary in dat.opts:
		rows.append(await option(r,dat.pads,float(dat.target_road_m)))
	var out:={
		"status":"PASS_ISOLATED_GEOMETRY_AND_STREAMING__HOLD_PRODUCTION" if errors.is_empty() else "FAIL_CONTROL_OR_INTEGRATION",
		"base":dat.source_pin,"common_civic_road_origin_xyz":dat.civic_xyz,"scenario":scenario,
		"live_map_changed":false,"assignments":null,"synthetic_outside_dimensions_only":true,"native_extension_portal_approved":false,
		"corridors":rows,"errors":errors}
	print("PANJ_RESULT="+JSON.stringify(out))
	quit(0 if errors.is_empty() else 3)
