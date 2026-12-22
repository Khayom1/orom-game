extends MeshInstance3D
## Visual re-skin of the EXISTING school path immediately inside the open gate.
## Local origin is the authored Gate anchor; art only, no new path or school program.
const FINISH := preload("res://assets/panj_yozgand/small_school/courtyard_arrival.gdshader")
const TERRAIN_SEAM_FIX := preload("res://assets/panj_yozgand/small_school/courtyard_coplanar_fix.gd")
const GRIT := preload("res://assets/yozgand_real/road_aggregate.webp")
const X_START := -1.51 # Civic footway visual extension stops near ~1.35m.
const X_END := -7.96   # Last modeled .87m paver row ends here; ramp approach unchanged.
const HALF_WIDTH := 1.04
const SEGMENTS := 9

func _ready() -> void:
	# Both yard and terrain retain their existing position and collision.
	TERRAIN_SEAM_FIX.install(get_parent() as Node3D)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(SEGMENTS + 1):
		var x := lerpf(X_START, X_END, float(i) / SEGMENTS)
		for j in range(3):
			var z := (float(j) - 1.) * HALF_WIDTH
			# Existing model paver tops are 9–11 mm above the yard floor.
			# 28 mm is just a visual finish above the old faces, not a step.
			vertices.append(Vector3(x, .028, z))
			normals.append(Vector3.UP)
			uv.append(Vector2(-x, z))
		if i > 0:
			for j in range(2):
				var a := (i - 1) * 3 + j
				indices.append_array(PackedInt32Array([a, a + 1, a + 4, a, a + 4, a + 3]))
	var recipe := []
	recipe.resize(Mesh.ARRAY_MAX)
	recipe[Mesh.ARRAY_VERTEX] = vertices
	recipe[Mesh.ARRAY_NORMAL] = normals
	recipe[Mesh.ARRAY_TEX_UV] = uv
	recipe[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, recipe)
	var finish := ShaderMaterial.new()
	finish.shader = FINISH
	finish.set_shader_parameter("aggregate_tile", GRIT)
	result.surface_set_material(0, finish)
	mesh = result
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visibility_range_end = 56.0
