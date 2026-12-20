extends Node3D
## Small-scale art anchored to named public water points. No surveyed section,
## calibrated discharge, direction of flow, access or buried crossing asserted.
const CHANNEL_SHADER: Shader = preload("roadside_hydrology.gdshader")
const SHALLOW_SHADER: Shader = preload("roadside_shallow_film.gdshader")
const SHALLOW_DEPTH_M := .123
const WET_BANK_PROFILE := [-1.07,-.76,-.44,-.30,-.21,.00,.21,.30,.44,.76,1.07]
const EDGE_LIFT := [.0,.026,.151,.126,.050,.014,.052,.130,.156,.023,.0]
const PIGMENT := [0.,.07,.27,.45,.84,1.,.84,.45,.27,.07,0.]
const MIN_DRIVELINE_M := 11.75
var reed_sprays:=0
var gravel_groups:=0
var route: Node3D
var placements: Array[Dictionary] = []
var shown := 0
# Contact strips are built from the same warped, height-sampled rows as the
# visible film; do not extend a water plane along a real-world point feature.
var _damp_reaches:Array[Dictionary]=[]

# A tiny authored Solo gameplay surface, not topography or a permanent waterway.
# Shared exact triangles drive both rendering and the X/Z point query.
var _shallow_faces := PackedVector3Array()
var _shallow_bounds := Rect2()
var _shallow_mesh:MeshInstance3D
var solo_basin:IrrigationBasin

func enable_solo_shallows()->void:
	if is_instance_valid(_shallow_mesh):_shallow_mesh.show()

func enable_solo_water()->void:
	enable_solo_shallows()
	if is_instance_valid(solo_basin):return
	var proposed:=IrrigationBasin.new()
	if not proposed.build(route,_shallow_bounds,SHALLOW_SHADER):
		proposed.free()
		return
	solo_basin=proposed
	solo_basin.name="SoloIrrigationBasin"
	add_child(solo_basin)

func solo_surface_at(x:float,z:float)->float:
	if is_instance_valid(solo_basin):
		var basin_level:=solo_basin.surface_at(Vector2(x,z))
		if is_finite(basin_level):return basin_level
	return shallow_surface_at(x,z)

func solo_bed_at(x:float,z:float)->float:
	if is_instance_valid(solo_basin):
		var basin_bed:=solo_basin.bed_at(Vector2(x,z))
		if is_finite(basin_bed):return basin_bed
	return shallow_bed_at(x,z)

func shallow_surface_at(x:float,z:float)->float:
	var p:=Vector2(x,z)
	if not _shallow_bounds.has_point(p):return -INF
	for i in range(0,_shallow_faces.size(),3):
		var a:=_shallow_faces[i];var b:=_shallow_faces[i+1];var c:=_shallow_faces[i+2]
		var e:=Vector2(b.x-a.x,b.z-a.z);var f:=Vector2(c.x-a.x,c.z-a.z)
		var d:=p-Vector2(a.x,a.z)
		var denom:=e.cross(f)
		if absf(denom)<.000001:continue
		var u:=d.cross(f)/denom;var v:=e.cross(d)/denom
		if minf(u,v)>=0. and u+v<=1.:
			return a.y+u*(b.y-a.y)+v*(c.y-a.y)
	return -INF

func shallow_bed_at(x:float,z:float)->float:
	var p:=Vector2(x,z)
	return route.base_height(p) if _shallow_bounds.has_point(p) else INF

func _build_shallow_mesh()->void:
	if _shallow_faces.is_empty():return
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_shallow_bounds=Rect2(Vector2(_shallow_faces[0].x,_shallow_faces[0].z),Vector2.ZERO)
	for p in _shallow_faces:
		_shallow_bounds=_shallow_bounds.expand(Vector2(p.x,p.z))
		st.set_uv(Vector2(p.x,p.z));st.add_vertex(p)
	st.generate_normals()
	var surface:=ShaderMaterial.new()
	surface.shader=SHALLOW_SHADER;st.set_material(surface)
	_shallow_mesh=MeshInstance3D.new()
	_shallow_mesh.name="IllustrativeChorsuShallows"
	_shallow_mesh.mesh=st.commit()
	_shallow_mesh.visibility_range_end=80.
	_shallow_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shallow_mesh.hide()
	add_child(_shallow_mesh)

func damp_ground_weight(at:Vector3)->float:
	var p:=Vector2(at.x,at.z)
	var weight:=0.0
	for reach:Dictionary in _damp_reaches:
		var bounds:Rect2=reach.bounds
		if not bounds.has_point(p):continue
		var rows:PackedVector3Array=reach.rows
		var radii:PackedFloat32Array=reach.radii
		var fades:PackedFloat32Array=reach.fades
		for i in range(1,rows.size()):
			var a:=rows[i-1];var b:=rows[i]
			var offset:=p-Vector2(a.x,a.z);var edge:=Vector2(b.x-a.x,b.z-a.z)
			var t:=clampf(offset.dot(edge)/maxf(edge.length_squared(),.00001),0.,1.)
			var r:=lerpf(radii[i-1],radii[i],t)
			var d2:=(offset-t*edge).length_squared()
			if d2>=r*r:continue
			if absf(at.y-lerpf(a.y,b.y,t))>.20:continue
			var radial:=1.-smoothstep(.4,1.,sqrt(d2)/r)
			weight=maxf(weight,lerpf(fades[i-1],fades[i],t)*radial)
	return weight

func setup(records: Array, road: Node3D) -> Dictionary:
	route=road
	var shader := ShaderMaterial.new()
	shader.shader=CHANNEL_SHADER
	shader.set_shader_parameter("aggregate_tile", preload("res://assets/yozgand_real/road_aggregate.webp"))
	var rejected := 0
	for raw in records:
		var d: Dictionary = raw
		var points: PackedVector2Array = PackedVector2Array()
		for xz in d["coordinates"]:
			points.append(Vector2(float(xz[0]),float(xz[1])))
		if points.size()<2 or not _can_fit(points):
			rejected+=1
			continue
		var interval:Array=d.get("illustrative_wade_interval_m",[])
		var wade:=Vector2(float(interval[0]),float(interval[1])) if interval.size()==2 else Vector2.ZERO
		var art := _make_channel(points, shader, float(d.get("wetness",0.0)),wade)
		if art==null:
			rejected+=1
			continue
		art.name=str(d["id"])
		art.set_meta("evidence_status",d["evidence_status"])
		art.set_meta("verified_anchors",d["verified_anchors"])
		art.visibility_range_end=160.0
		art.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(art)
		d["geometry_triangles"]=art.mesh.surface_get_array_len(0)/3
		placements.append(d)
		shown+=1
	_build_shallow_mesh()
	return {"decorated_reaches":shown, "rejected_unsafe":rejected, "render_surfaces":shown,
		"colliders_added":0, "reed_sprays":reed_sprays, "gravel_groups":gravel_groups,
		"shallow_surfaces":int(is_instance_valid(_shallow_mesh)), "shallow_triangles":_shallow_faces.size()/3}

func _can_fit(points: PackedVector2Array) -> bool:
	for i in range(points.size()-1):
		var a:Vector2=points[i]
		var b:Vector2=points[i+1]
		var n:=Vector2(-(b-a).y,(b-a).x).normalized()
		for j in range(ceili(a.distance_to(b)/.45)+1):
			var p:=a.lerp(b,minf(1.,float(j)*.45/maxf(.01,a.distance_to(b))))
			for k in [-1.07,0.,1.07]:
				var q:Vector2=p+n*float(k)
				var where:Vector3=route.nearest(q)
				if not where.is_finite() or where.z<MIN_DRIVELINE_M:
					return false
	return true

func _make_channel(points:PackedVector2Array, material:Material,wetness:float,wade:Vector2) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last:PackedVector3Array=[]
	var shallow_last:=PackedVector3Array()
	var shallow_faces:=PackedVector3Array()
	var centers:=PackedVector3Array()
	var radii:=PackedFloat32Array()
	var fades:=PackedFloat32Array()
	var wet_bounds:=Rect2()
	var last_fade:=0.0
	var last_s:=0.0
	var reached:=0.0
	var rng:=RandomNumberGenerator.new();rng.seed=583294+roundi(points[0].x*7.)
	var length:=0.0
	for i in range(points.size()-1):
		length+=points[i].distance_to(points[i+1])
	for i in range(points.size()-1):
		var a:Vector2=points[i]
		var b:Vector2=points[i+1]
		var heading:Vector2=(b-a).normalized()
		var side:=Vector2(-heading.y,heading.x)
		var span:=a.distance_to(b)
		var cuts:=maxi(1,ceili(span/.55))
		for j in range(cuts+1):
			if i>0 and j==0:continue
			var at:=a.lerp(b,float(j)/cuts)
			var s:=reached+float(j)/cuts*span
			var fade:=smoothstep(0.,2.85,minf(s,length-s))
			var center:=.078*sin(s*.94)*pow(sin(PI*float(j)/cuts),2.0)
			var swell:=.94+.050*sin(s*1.04)+.029*sin(s*2.87-.7)
			var row:PackedVector3Array=[]
			for c in WET_BANK_PROFILE.size():
				var off:=clampf(center+float(WET_BANK_PROFILE[c])*swell,-1.07,1.07)
				var bpt:Vector2=at+side*off
				var y:float=route.base_height(bpt)
				if not is_finite(y):return null
				var crest:float=float(EDGE_LIFT[c])*(.81+.16*sin(s*1.35+c*.53))
				row.append(Vector3(bpt.x,y+.010+crest*fade,bpt.y))
			# The original shader uses the central high-pigment band only.
			# Save that finite strip, not the entire decorative bank or dry motif.
			if wetness>.4:
				var c:=row[5]
				var middle:=Vector2(c.x,c.z);var edge:=Vector2(row[6].x,row[6].z)
				var radius:=middle.distance_to(edge)
				var row_bounds:=Rect2(middle-Vector2.ONE*radius,Vector2.ONE*radius*2.)
				wet_bounds=row_bounds if centers.is_empty() else wet_bounds.merge(row_bounds)
				centers.append(c);radii.append(radius)
				fades.append(fade*smoothstep(.4,.95,wetness))
				if s>wade.x and s<wade.y:
					# Smooth, very shallow end caps follow the existing bank rows.
					# Keep the water line within the central illustrative film.
					var taper:=smoothstep(0.,.57,minf(s-wade.x,wade.y-s))
					var y:float=route.base_height(middle)+lerpf(.027,SHALLOW_DEPTH_M,taper)
					var half_width:=radius*lerpf(.24,.70,taper)
					var left:=middle-side*half_width;var right:=middle+side*half_width
					var shallow:=PackedVector3Array([Vector3(left.x,y,left.y),Vector3(right.x,y,right.y)])
					if shallow_last.size()==2:
						shallow_faces.append_array(PackedVector3Array([
							shallow_last[0],shallow[0],shallow[1],shallow_last[0],shallow[1],shallow_last[1]
						]))
					shallow_last=shallow
			if not last.is_empty():
				for c in range(row.size()-1):
					_put(st,last,c,last_s,last_fade,wetness);_put(st,row,c,s,fade,wetness);_put(st,row,c+1,s,fade,wetness)
					_put(st,last,c,last_s,last_fade,wetness);_put(st,row,c+1,s,fade,wetness);_put(st,last,c+1,last_s,last_fade,wetness)
			if fade>.68:
				for shoulder in [2,8]:
					# Short intermittent tufts keep the shoulders soft without
					# drawing a false linear riparian belt beyond the mapped points.
					var chance:=.075 if wetness<.5 else .36
					if rng.randf()<chance:
						_make_tuft(st,row[shoulder],rng,wetness)
						reed_sprays+=1
					if rng.randf()<(.22 if wetness>.5 else .095):
						_make_gravel(st,row[shoulder],rng)
						gravel_groups+=1
			last=row;last_fade=fade;last_s=s
		reached+=span
	if centers.size()>1:
		_damp_reaches.append({"bounds":wet_bounds,"rows":centers,"radii":radii,"fades":fades})
	_shallow_faces.append_array(shallow_faces)
	st.generate_normals()
	st.set_material(material)
	var node:=MeshInstance3D.new()
	node.mesh=st.commit()
	return node

func _put(st:SurfaceTool, row:PackedVector3Array,i:int,s:float,fade:float,wetness:float) -> void:
	st.set_uv(Vector2(WET_BANK_PROFILE[i],s))
	st.set_color(Color(PIGMENT[i],fade,clampf(wetness,0.,1.)))
	st.add_vertex(row[i])

func _small_tri(st:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,t:Color,u:Color,v:Color)->void:
	st.set_uv(Vector2.ZERO);st.set_color(t);st.add_vertex(a)
	st.set_color(u);st.add_vertex(b)
	st.set_color(v);st.add_vertex(c)

func _make_tuft(st:SurfaceTool,base:Vector3,rng:RandomNumberGenerator,wet:float)->void:
	var stages:=4 if wet<.5 else rng.randi_range(5,9)
	var shade:=.24+.58*rng.randf()
	for _n in stages:
		var direction:=rng.randf()*TAU
		var foot:=Vector3(cos(direction),0,sin(direction))
		var side:=foot.cross(Vector3.UP)
		var p:=base+foot*rng.randf_range(.02,.12)-Vector3.UP*.015
		var height:=rng.randf_range(.22,.49) if wet>.5 else rng.randf_range(.09,.22)
		var weight:=rng.randf_range(.023,.045)
		var spread:=rng.randf_range(.055,.23)
		var hinge:=p+Vector3.UP*height*.67+foot*spread*.33
		var tip:=p+Vector3.UP*height+foot*spread
		var p0:=p-side*weight;var p1:=p+side*weight
		var q0:=hinge-side*weight*.49;var q1:=hinge+side*weight*.49
		var bottom:=Color(.06,shade,.42 if wet>.5 else .82,.48)
		var middle:=Color(.71,shade,.47 if wet>.5 else .85,.48)
		var high:=Color(.95,shade,.61 if wet>.5 else .92,.48)
		_small_tri(st,p0,p1,q0,bottom,bottom,middle);_small_tri(st,p1,q1,q0,bottom,middle,middle)
		_small_tri(st,q0,q1,tip,middle,middle,high)

func _make_gravel(st:SurfaceTool,base:Vector3,rng:RandomNumberGenerator)->void:
	for _n in rng.randi_range(2,4):
		var p:=base+Vector3(rng.randf_range(-.105,.105),-.009,rng.randf_range(-.11,.11))
		var r:=rng.randf_range(.025,.067)
		var peak:=p+Vector3(r*.12,r*.55,0)
		var shade:=rng.randf()
		for i in 5:
			var a:=float(i)*TAU/5.
			var b:=float(i+1)*TAU/5.
			var c:=p+Vector3(cos(a)*r,0,sin(a)*r*.74)
			var d:=p+Vector3(cos(b)*r,0,sin(b)*r*.74)
			var low:=Color(.38+.47*shade,.13,.02,.17)
			var high:=Color(.56+.37*shade,.50,.02,.17)
			_small_tri(st,c,d,peak,low,low,high)

# A fictional in-game retention basin opposite Chorsu's documented shallow
# reach: a lined field structure, not evidence of a reservoir or deep ditch
# in the real village. Unified finite water footprint and native walkable liner.
class IrrigationBasin extends Node3D:
	const STATION := 4257.
	const OFFSET := 27.
	const HALF_WIDTH := 2.30
	const OUTER_HALF := 3.30
	const DEPTH := 1.80
	const LENGTHS := [-20.,-9.,-7.8,-2.4,2.4,7.8,9.,20.]
	var center := Vector2.ZERO
	var along := Vector2.ZERO
	var across := Vector2.ZERO
	var level := -INF
	var water_half_span := 0.
	var floor_y := 0.
	var lo_dry_y := PackedFloat32Array()
	var hi_dry_y := PackedFloat32Array()
	var profile := PackedFloat32Array()
	var world_bounds := Rect2()
	var min_centerline_m := INF
	var liner:StaticBody3D
	var water_mesh:MeshInstance3D

	func _world(u:float,v:float)->Vector2:
		return center+along*u+across*v

	func _vertex(u:float,v:float,y:float)->Vector3:
		var p:=_world(u,v)
		return Vector3(p.x,y,p.y)

	func _station(at:Vector2)->Vector2:
		var delta:=at-center
		return Vector2(delta.dot(along),delta.dot(across))

	func surface_at(at:Vector2)->float:
		if not at.is_finite() or not world_bounds.has_point(at):return -INF
		var p:=_station(at)
		return level if absf(p.x)<water_half_span and absf(p.y)<HALF_WIDTH else -INF

	func bed_at(at:Vector2)->float:
		if not is_finite(surface_at(at)):return INF
		var u:=absf(_station(at).x)
		var t:=clampf((u-LENGTHS[4])/(LENGTHS[5]-LENGTHS[4]),0.,1.)
		return lerpf(floor_y,level+.18,t)

	func build(road:Node3D,protected_water:Rect2,water_shader:Shader)->bool:
		if not is_instance_valid(road):return false
		var a:Vector3=road.point_at(STATION-.5)
		var b:Vector3=road.point_at(STATION+.5)
		var p:Vector3=road.point_at(STATION)
		along=Vector2(b.x-a.x,b.z-a.z).normalized()
		if along.length_squared()<.99:return false
		across=Vector2(-along.y,along.x)
		center=Vector2(p.x,p.z)+across*OFFSET
		if not _clear_mapped_buildings(road):return false
		# Check supported route corridor and both ends of the native wet bed,
		# separately from the map-anchored shallow surface.
		var high:=-INF
		for u in range(-20,21,2):
			for v:float in [-OUTER_HALF,0.,OUTER_HALF]:
				var q:=_world(u,v)
				var nearest:Vector3=road.nearest(q)
				var ground:float=road.base_height(q)
				if not is_finite(ground) or not nearest.is_finite() or nearest.z<20. or nearest.z>34. or protected_water.grow(4.).has_point(q):return false
				min_centerline_m=minf(min_centerline_m,nearest.z)
				if absf(float(u))<=8.:high=maxf(high,ground)
		floor_y=high+.10
		level=floor_y+DEPTH
		var wall_top:=level+.18
		water_half_span=lerpf(float(LENGTHS[4]),float(LENGTHS[5]),DEPTH/(wall_top-floor_y))
		world_bounds=Rect2(_world(-water_half_span,-HALF_WIDTH),Vector2.ZERO)
		for uv:Vector2 in [Vector2(-water_half_span,HALF_WIDTH),Vector2(water_half_span,-HALF_WIDTH),Vector2(water_half_span,HALF_WIDTH)]:
			world_bounds=world_bounds.expand(_world(uv.x,uv.y))
		world_bounds=world_bounds.grow(.02)
		for v:float in [-HALF_WIDTH,HALF_WIDTH]:
			var lo:=float(road.base_height(_world(LENGTHS[0],v)))+.012
			var hi:=float(road.base_height(_world(LENGTHS[-1],v)))+.012
			if not is_finite(lo) or not is_finite(hi) or maxf(absf(wall_top-lo),absf(wall_top-hi))>3.4:return false
			lo_dry_y.append(lo)
			hi_dry_y.append(hi)
		profile=PackedFloat32Array([0.,wall_top,wall_top,floor_y,floor_y,wall_top,wall_top,0.])
		if not _build_liner(road,wall_top) or not _build_water(water_shader):return false
		set_meta("origin",&"fictional_game_irrigation_structure")
		return true

	func _clear_mapped_buildings(road:Node3D)->bool:
		var mapped:=road.get_parent().get_node_or_null("MappedRoadsideContext")
		if not is_instance_valid(mapped):return false
		# Include both dry landings and the straight native path from the road
		# edge. Use complete projected roof footprints (not their centers); do
		# not move or unblock any source building to fit this fictional feature.
		var full:=Rect2(-24.,-OUTER_HALF-.8,48.,2.*OUTER_HALF+1.6)
		var approach:=Rect2(-24.,-OFFSET,4.,OFFSET+1.)
		var cell:=floori(STATION/float(mapped.CELL))
		for k in range(cell-1,cell+2):
			var b:Dictionary=mapped.bins.get(k,{})
			for row:Dictionary in b.get("buildings",[]):
				if row.footprint.size()<3:continue
				var a:Array=row.footprint[0]
				var footprint:=Rect2(_station(Vector2(float(a[0]),float(a[1]))),Vector2.ZERO)
				for raw:Array in row.footprint:
					footprint=footprint.expand(_station(Vector2(float(raw[0]),float(raw[1]))))
				if footprint.grow(.90).intersects(full) or footprint.grow(.90).intersects(approach):return false
		return true

	func _piece(out:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,d:Vector3,desired:Vector3)->void:
		_tri(out,a,b,c,desired);_tri(out,a,c,d,desired)

	func _tri(out:SurfaceTool,a:Vector3,b:Vector3,c:Vector3,desired:Vector3)->void:
		var geometric:Vector3=(b-a).cross(c-a)
		if geometric.length_squared()<.00000001:return
		geometric=geometric.normalized()
		# Godot front faces are clockwise. Orient toward the traversable side.
		var points:=PackedVector3Array([a,c,b]) if geometric.dot(desired)>0. else PackedVector3Array([a,b,c])
		for p in points:
			out.set_normal(geometric if geometric.dot(desired)>0. else -geometric)
			out.set_uv(Vector2(p.x,p.z))
			out.add_vertex(p)

	func _row(i:int,side:int)->Vector3:
		var y:float=profile[i]
		if i==0:y=lo_dry_y[side]
		elif i==LENGTHS.size()-1:y=hi_dry_y[side]
		return _vertex(LENGTHS[i],HALF_WIDTH*(-1. if side==0 else 1.),y)

	func _build_liner(road:Node3D,wall_top:float)->bool:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(1,LENGTHS.size()):
			_piece(st,_row(i-1,0),_row(i-1,1),_row(i,1),_row(i,0),Vector3.UP)
			for side in 2:
				var plus:float=-1. if side==0 else 1.
				var a:=_row(i-1,side);var b:=_row(i,side)
				var ay:float=a.y if i==1 else wall_top
				var by:float=b.y if i==LENGTHS.size()-1 else wall_top
				var cap_a:=Vector3(a.x,ay,a.z);var cap_b:=Vector3(b.x,by,b.z)
				var outward:=Vector3(across.x,0.,across.y)*plus
				if a.distance_squared_to(cap_a)+b.distance_squared_to(cap_b)>.0001:
					_piece(st,a,b,cap_b,cap_a,-outward)
				var outer_a:=_world(LENGTHS[i-1],OUTER_HALF*plus)
				var outer_b:=_world(LENGTHS[i],OUTER_HALF*plus)
				var toe_a:=Vector3(outer_a.x,float(road.base_height(outer_a))-.04,outer_a.y)
				var toe_b:=Vector3(outer_b.x,float(road.base_height(outer_b))-.04,outer_b.y)
				_piece(st,cap_a,cap_b,toe_b,toe_a,outward+Vector3.UP*.12)
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color("#807867")
		material.roughness=.94
		st.set_material(material)
		var skin:=MeshInstance3D.new()
		skin.name="RetentionLiner"
		skin.mesh=st.commit()
		if skin.mesh==null or skin.mesh.get_surface_count()!=1:
			skin.free()
			return false
		skin.visibility_range_end=125.
		add_child(skin)
		liner=StaticBody3D.new()
		liner.name="BasinLinerSupport"
		liner.collision_layer=1
		liner.collision_mask=0
		liner.set_meta("road_surface","dry_asphalt")
		var poly:=skin.mesh.create_trimesh_shape()
		if poly==null:
			liner.free()
			return false
		poly.backface_collision=false
		var support:=CollisionShape3D.new()
		support.shape=poly
		liner.add_child(support)
		add_child(liner)
		return true

	func _build_water(shader:Shader)->bool:
		var st:=SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_piece(st,_vertex(-water_half_span,-HALF_WIDTH,level),_vertex(-water_half_span,HALF_WIDTH,level),
			_vertex(water_half_span,HALF_WIDTH,level),_vertex(water_half_span,-HALF_WIDTH,level),Vector3.UP)
		var material:=ShaderMaterial.new()
		material.shader=shader
		st.set_material(material)
		water_mesh=MeshInstance3D.new()
		water_mesh.name="FiniteBasinSurface"
		water_mesh.mesh=st.commit()
		if water_mesh.mesh==null or water_mesh.mesh.get_faces().size()!=6:
			water_mesh.free()
			return false
		water_mesh.visibility_range_end=125.
		water_mesh.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water_mesh)
		return true
