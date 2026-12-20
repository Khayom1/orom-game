extends Node3D
## Authored bounce from the mosque's existing HallPracticalB. No Light3D,
## no extra day/night time source and no mod to the original fixture.
const FINISH=preload("ayvon_entry_spill.gdshader")
const PAVING_LIFT=.030
const THRESHOLD_HALF_WIDTH=1.10
const NIGHT_SPILL_GAIN:=.62
var surface:MeshInstance3D
var bounds:=Rect2()
var _room:OmniLight3D
var _tex:ShaderMaterial
var _last_energy:=-1.0
var _spill_gain:=1.0


func _ready()->void:
	set_process(false)
	var room:=get_parent().get_node_or_null("HallPracticalB") as OmniLight3D
	var entry:=get_parent().get_node_or_null("AyvonEntrance") as Marker3D
	if room==null or entry==null:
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
	# Sample distance from the actual practical, not the overlay origin.
	tex.set_shader_parameter("source_local",to_local(room.global_position))
	tex.set_shader_parameter("fade_begin",room.distance_fade_begin)
	tex.set_shader_parameter("fade_length",room.distance_fade_length)
	tex.set_shader_parameter("distance_fade",room.distance_fade_enabled)
	_room=room
	_tex=tex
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

	_room.visibility_changed.connect(_source_visibility)
	visibility_changed.connect(_source_visibility)
	_room.tree_exiting.connect(_source_exiting)
	_source_visibility()

func _source_exiting()->void:
	set_process(false)
	if is_instance_valid(surface):surface.hide()

func _source_visibility()->void:
	if not is_instance_valid(surface) or not is_instance_valid(_room):return
	var active:=is_visible_in_tree() and _room.is_visible_in_tree()
	set_process(active)
	if not active:
		surface.hide()
		return
	_last_energy=-1.
	_sync_energy()

func set_district_lighting_mode(district_mode:int)->void:
	# Limit the painted outward reflection, not the source lamp or scene
	# exposure. Preserve the existing daytime/dusk entrance entirely.
	var next_gain:float=NIGHT_SPILL_GAIN if district_mode==2 else 1.
	if is_equal_approx(next_gain,_spill_gain):return
	_spill_gain=next_gain
	if is_instance_valid(_room) and is_instance_valid(_tex) and is_processing():
		_sync_energy()


func _sync_energy()->void:
	# One existing, fixed-colour hall fixture in this isolated district. Only
	# mirror its energy when changed; no scene scans, camera polling or lights.
	var energy:=clampf(_room.light_energy,0.,1.)*_spill_gain
	if energy==_last_energy:return
	_last_energy=energy
	surface.visible=energy>.001
	_tex.set_shader_parameter("lamp_strength",energy)

func _process(_dt:float)->void:
	_sync_energy()
