extends Node3D
## Small-scale art anchored to named public water points. No surveyed section,
## calibrated discharge, direction of flow, access or buried crossing asserted.
const CHANNEL_SHADER: Shader = preload("roadside_hydrology.gdshader")
const WET_BANK_PROFILE := [-1.07,-.76,-.44,-.30,-.21,.00,.21,.30,.44,.76,1.07]
const EDGE_LIFT := [.018,.07,.36,.22,.10,.072,.10,.22,.36,.07,.018]
const PIGMENT := [0.,.16,.24,.39,.82,1.,.82,.39,.24,.16,0.]
const MIN_DRIVELINE_M := 11.75
var route: Node3D
var placements: Array[Dictionary] = []
var shown := 0

func setup(records: Array, road: Node3D) -> Dictionary:
	route=road
	var shader := ShaderMaterial.new()
	shader.shader=CHANNEL_SHADER
	shader.set_shader_parameter("aggregate", preload("res://assets/yozgand_real/road_aggregate.webp"))
	var rejected := 0
	for raw in records:
		var d: Dictionary = raw
		var points: PackedVector2Array = PackedVector2Array()
		for xz in d["coordinates"]:
			points.append(Vector2(float(xz[0]),float(xz[1])))
		if points.size()<2 or not _can_fit(points):
			rejected+=1
			continue
		var art := _make_channel(points, shader, float(d.get("wetness",0.0)))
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
	return {"decorated_reaches":shown, "rejected_unsafe":rejected, "render_surfaces":shown, "colliders_added":0}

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

func _make_channel(points:PackedVector2Array, material:Material,wetness:float) -> MeshInstance3D:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var last:PackedVector3Array=[]
	var last_fade:=0.0
	var last_s:=0.0
	var reached:=0.0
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
			var fade:=smoothstep(0.,1.6,minf(s,length-s))
			var row:PackedVector3Array=[]
			for c in WET_BANK_PROFILE.size():
				var bpt:Vector2=at+side*float(WET_BANK_PROFILE[c])
				var y:float=route.base_height(bpt)
				if not is_finite(y):return null
				row.append(Vector3(bpt.x,y+.018+float(EDGE_LIFT[c])*fade,bpt.y))
			if not last.is_empty():
				for c in range(row.size()-1):
					_put(st,last,c,last_s,last_fade,wetness);_put(st,row,c,s,fade,wetness);_put(st,row,c+1,s,fade,wetness)
					_put(st,last,c,last_s,last_fade,wetness);_put(st,row,c+1,s,fade,wetness);_put(st,last,c+1,last_s,last_fade,wetness)
			last=row;last_fade=fade;last_s=s
		reached+=span
	st.generate_normals()
	st.set_material(material)
	var node:=MeshInstance3D.new()
	node.mesh=st.commit()
	return node

func _put(st:SurfaceTool, row:PackedVector3Array,i:int,s:float,fade:float,wetness:float) -> void:
	st.set_uv(Vector2(WET_BANK_PROFILE[i],s))
	st.set_color(Color(PIGMENT[i],fade,clampf(wetness,0.,1.)))
	st.add_vertex(row[i])
