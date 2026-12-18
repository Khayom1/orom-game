extends Node3D
## Authored bounce from the mosque's existing HallPracticalB. No Light3D,
## no extra day/night time source and no mod to the original fixture.
const FINISH=preload("ayvon_entry_spill.gdshader")
const PAVING_LIFT=.030
const THRESHOLD_HALF_WIDTH=1.10
var surface:MeshInstance3D
var bounds:=Rect2()

func _ready()->void:
	var room:=get_parent().get_node_or_null("HallPracticalB") as OmniLight3D
	var entry:=get_parent().get_node_or_null("AyvonEntrance") as Marker3D
	if room==null or entry==null or not room.visible or room.light_energy<.01:
		return
	var at:Vector3=entry.position
	# Visible opening is at x=-33.0, 40 cm behind the existing walk marker.
	# Old stone stays intact, including its material, wear and paver seams.
	var line:=at-Vector3(.400,0.,0.)
	if absf(line.x+33.)>.05 or absf(line.z-64.)>.05 or room.position.x>=line.x:
		return # Fail closed if the existing entrance is remodeled.
	line.y+=PAVING_LIFT
	var x0:=-1.42
	var x1:=5.04
	var z0:=-1.92
	var z1:=2.76
	bounds=Rect2(Vector2(line.x+x0,line.z+z0),Vector2(x1-x0,z1-z0))
	var points:=PackedVector2Array([Vector2(x0,z0),Vector2(x0,z1),Vector2(x1,z1),Vector2(x1,z0)])
	var tex:=ShaderMaterial.new()
	tex.shader=FINISH
	tex.set_shader_parameter("lamp_color",room.light_color)
	tex.set_shader_parameter("lamp_strength",minf(1.0,room.light_energy))
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(tex)
	for i in [0,1,2,0,2,3]:
		var p:=points[i]
		st.set_uv(p)
		st.set_normal(Vector3.UP)
		st.add_vertex(line+Vector3(p.x,0.,p.y))
	st.index()
	surface=MeshInstance3D.new()
	surface.name="ExistingHallLightThreshold"
	surface.mesh=st.commit()
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.visibility_range_end=33.
	surface.visibility_range_end_margin=3.
	add_child(surface)
