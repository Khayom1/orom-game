extends RefCounted
## Physical visual aprons feathering the centre's pavement back across the
## actual surveyed valley and visitor tracks. No collider or input changes.
const Layout=preload("res://game/rural_layout.gd")
const STONE=preload("res://assets/surfaces/dry_river_pebbles.jpg")
const ORIGIN:=Vector3(280,92,1530)
const ROAD_ENDS: Array = [
	[[Vector2(280.0,1482.63),Vector2(280.0,1479.95),Vector2(280.0,1475.25)],3.46],
	[[Vector2(280.0,1576.63),Vector2(280.49,1578.45),Vector2(282.38,1580.07),Vector2(286.2,1583.12)],3.42],
	[[Vector2(316.82,1485.8),Vector2(320.20,1485.8),Vector2(322.50,1487.30),Vector2(323.05,1488.67)],1.83]
]
const SHADER:="""
shader_type spatial;
render_mode depth_draw_never, cull_disabled;
uniform sampler2D quarry : source_color, filter_linear_mipmap, repeat_enable;
varying vec2 ground;
void vertex(){ground=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;}
void fragment() {
	float v=UV.y;
	float side=UV.x;
	vec3 gravel=texture(quarry,ground*.68).rgb;
	float stochastic=dot(gravel,vec3(.33,.52,.15));
	float coarse=texture(quarry,ground*.123+.08).r;
	float tooth=(coarse-.23)*.96+(stochastic-.24)*.55;
	float rag=abs(side)+(stochastic-.32)*.27+(coarse-.24)*.25;
	float edge=1.-smoothstep(.66,1.0,rag);
	float opening=smoothstep(.005,.15,v);
	float plateau=smoothstep(.22,.81,v+tooth+rag*.14);
	float fade=1.-smoothstep(.47,1.02,v+tooth*.31);
	float crossing=exp(-pow((abs(side)-.32)*5.1,2.0));
	vec3 tarmac=vec3(.109,.119,.122)*(1.+(stochastic-.23)*.50);
	vec3 aggregate=vec3(.189,.158,.119)*(1.+(stochastic-.23)*.72);
	aggregate=mix(aggregate,aggregate*.76,crossing*.35);
	ALBEDO=mix(tarmac,aggregate,plateau);
	ROUGHNESS=.94;
	SPECULAR=.12;
	ALPHA=clamp(opening*edge*fade*(1.24-plateau*.43),0.,1.);
}
"""

static func mount(parent:Node3D)->MeshInstance3D:
	var tool:=SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for road in ROAD_ENDS:
		_strip(tool,road[0],road[1])
	tool.index()
	var patch:=MeshInstance3D.new()
	patch.name="WeatheredValleyJoints"
	patch.mesh=tool.commit()
	var shader:=Shader.new();shader.code=SHADER
	var mat:=ShaderMaterial.new();mat.shader=shader
	mat.set_shader_parameter("quarry",STONE)
	patch.material_override=mat
	patch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	patch.visibility_range_end=234.0
	parent.add_child(patch)
	return patch

static func _strip(st:SurfaceTool,points:Array,width:float)->void:
	var length:=0.0
	for j in range(1,points.size()):length+=points[j-1].distance_to(points[j])
	var walked:=0.0
	for j in range(1,points.size()):
		var a:Vector2=points[j-1]
		var b:Vector2=points[j]
		var d:=a.distance_to(b)
		var n:=ceili(d/.58)
		var left:=_cross_axis(points,j-1)
		var right:=_cross_axis(points,j)
		for k in n:
			for column in 6:
				var points3:=PackedVector3Array()
				var uvs:=PackedVector2Array()
				for corner in 4:
					var step:=float(k+floori(corner*.5))/n
					var across:float=(float(column+corner%2)/3.0-1.)
					var v:float=(walked+d*step)/length
					var axis:=left.lerp(right,step)
					var xz:=a.lerp(b,step)+axis*(across*width*(1.+v*.067))
					var y:=Layout.height(xz.x,xz.y)+lerpf(.029,.068,v)
					uvs.append(Vector2(across,v))
					points3.append(Vector3(xz.x,y,xz.y)-ORIGIN)
				_tri(st,points3,uvs,0,1,2)
				_tri(st,points3,uvs,1,3,2)
		walked+=d

static func _tri(st:SurfaceTool,positions:PackedVector3Array,uvs:PackedVector2Array,a:int,b:int,c:int)->void:
	var facing:float=(positions[c]-positions[a]).cross(positions[b]-positions[a]).y
	if absf(facing)<.000001:return
	for ix in ([a,b,c] if facing>0.0 else [a,c,b]):
		st.set_uv(uvs[ix]);st.set_normal(Vector3.UP)
		st.add_vertex(positions[ix])

static func _cross_axis(q:Array,i:int)->Vector2:
	var here:Vector2=q[i]
	var back:Vector2=q[maxi(0,i-1)]
	var forward:Vector2=q[mini(i+1,q.size()-1)]
	var d:Vector2=(forward-back).normalized()
	if back==here and here==forward:return Vector2.RIGHT
	return Vector2(d.y,-d.x)

