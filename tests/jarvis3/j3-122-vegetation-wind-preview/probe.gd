extends SceneTree

const Wind = preload("res://phase.gd")
const Preview = preload("res://preview.tscn")
const MaterialSource = preload("res://sway.gdshader")
const TICKS := [0, 1, 13, 30, 60, 90, 119, 120, 173, 210, 239, 240, 241]
const COUNTS := {
	"mountain_juniper_near": 180, "mountain_juniper_far": 60,
	"sage_scrub_near": 126, "sage_scrub_far": 64,
	"alpine_cushion_near": 98, "alpine_cushion_far": 48,
}

var failures := 0
var checks := 0
var rows: Array = []

func _initialize() -> void:
	call_deferred("run")

func require(condition: bool, detail: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		if failures <= 15:
			push_error(detail)

func press(node: Node3D, code: int, echo := false) -> void:
	var input := InputEventKey.new()
	input.keycode = code
	input.pressed = true
	input.echo = echo
	node._unhandled_key_input(input)

func run() -> void:
	var node := Preview.instantiate()
	node.playing = false
	root.add_child(node)
	require(node.slots.size() == 6, "six pin-proven meshes")
	require(node.materials_by_species.size() == 3, "three shared species materials")
	require(MaterialSource.code.contains("COLOR.a") and not MaterialSource.code.contains("ALPHA"), "opaque wind input contract")
	require(root.get_camera_3d() != null, "camera active")
	var nodes_ok := true
	for item in node.find_children("*", "", true, false):
		if item is CollisionObject3D or item is AudioStreamPlayer3D or item is Timer:
			nodes_ok = false
	require(nodes_ok, "no physics/sound/timer simulation entities")
	for name in COUNTS:
		if not node.slots.has(name):
			require(false, "missing "+name)
			continue
		var mesh_instance: MeshInstance3D = node.slots[name]
		var mesh: Mesh = mesh_instance.mesh
		var material := mesh_instance.material_override as ShaderMaterial
		var species: String = name.rsplit("_", true, 1)[0]
		if material == null or mesh == null or mesh.get_surface_count() != 1:
			require(false, "material or one primitive "+name)
			continue
		require(material == node.materials_by_species[species], "LOD material not shared")
		require(material.shader == MaterialSource, "load actual shader resource")
		require(mesh_instance.extra_cull_margin >= Wind.MAX_AMPLITUDE_M, "cull guard no smaller than true maximum")
		require(mesh_instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "mesh shadows disabled")
		var camera := root.get_camera_3d()
		var bounds := mesh.get_aabb().grow(Wind.MAX_AMPLITUDE_M)
		if camera != null:
			for k in range(8):
				var corner := bounds.get_endpoint(k)
				require(camera.is_position_in_frustum(mesh_instance.to_global(corner)), "visible bounds with deformation margin: "+name)
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var triangle_count: int = (indices.size() if indices != null else vertices.size()) / 3
		require(triangle_count == COUNTS[name], "triangle count: "+name)
		require(colors.size() == vertices.size() and normals.size() == vertices.size(), "mesh RGBA/normal cardinality")
		if vertices.size() != colors.size() or vertices.size() != normals.size():
			continue
		var roots := 0
		var tips := 0
		var peak := 0.0
		var minimum_dot := 1.0
		var band := Vector2(1.0,0.0)
		for i in vertices.size():
			var p := vertices[i]
			var n := normals[i].normalized()
			var w := colors[i].a
			var norm_height := p.y / float(Wind.PROFILE[species].height)
			require(absf(w - norm_height) < 0.0041, "imported COLOR alpha not linear height within UNORM8 allowance")
			band = Vector2(minf(w,band.x),maxf(w,band.y))
			if w == 0.0:
				roots += 1
				require(is_zero_approx(p.y), "zero weight marker sits on the ground")
			if w == 1.0:
				tips += 1
			for tick in TICKS:
				var out := Wind.displaced(p, w, tick, species)
				var norm := Wind.corrected_normal(n, w, tick, species)
				var dis := out - p
				peak = maxf(dis.length(),peak)
				minimum_dot = minf(n.dot(norm),minimum_dot)
				require(out.is_finite() and norm.is_finite(), "finite geometry")
				require(dis.length() <= float(Wind.PROFILE[species].amplitude) + 0.000001, "amplitude cap")
				require(dis.y == 0.0, "model never floats")
				require(absf(norm.length() - 1.0) < 0.0001, "corrected unit normal")
				require(Wind.displaced(p,w,tick + Wind.PERIOD_TICKS,species) == out, "phase wrapping not exact")
				if w == 0.0:
					require(out == p and n.is_equal_approx(norm), "root position/normal untouched")
		require(band == Vector2(0,1) and roots > 0 and tips > 0, "weight endpoints lost")
		require(peak > float(Wind.PROFILE[species].amplitude)*0.90, "inert or weak fixture")
		require(minimum_dot > 0.98, "excessive normal change")
		rows.append({"asset":name,"triangles":triangle_count,"imported_vertices":vertices.size(),
			"roots":roots,"tips":tips,"max_tested_displacement_m":snappedf(peak,0.000001),
			"minimum_tested_normal_dot":snappedf(minimum_dot,0.000001)})
	for species in Wind.PROFILE:
		for tick in TICKS:
			node.set_tick(tick)
			var uniform = node.materials_by_species[species].get_shader_parameter("phase_cycles")
			# On headless dummy the parameter may be echoed even with no shader pipeline.
			require(uniform is float and is_equal_approx(uniform,Wind.phase_at(tick)), "uniform phase mismatch")
			for weight in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var p1 := Vector3(1.5, float(weight), 1.0)
				var p2 := Vector3(1.87, float(weight), -1.25)
				var d1 := Wind.displaced(p1,weight,tick,species) - p1
				var d2 := Wind.displaced(p2,weight,tick,species) - p2
				require(d1.distance_to(d2) < 0.000002, "matched weights must phase-match at both LODs")
			require(is_equal_approx(Wind.phase_at(tick),Wind.phase_at(tick-480)), "phase symmetric negative wrap")
	node.set_tick(0)
	press(node, KEY_LEFT)
	require(node.tick == 239 and not node.playing, "left wrap")
	press(node, KEY_RIGHT, true)
	require(node.tick == 239, "ignore OS key repeat")
	press(node, KEY_RIGHT)
	require(node.tick == 0 and not node.playing, "right wrap")
	press(node, KEY_SPACE)
	require(node.playing, "keyboard play")
	node._physics_process(1.0 / 60.0)
	require(node.tick == 1, "fixed step actually advances in play")
	press(node, KEY_HOME)
	require(node.tick == 0 and not node.playing, "reset is stable and paused")
	print("OROM_WIND_AUDIT " + JSON.stringify({"engine":Engine.get_version_info().string,
		"display":DisplayServer.get_name(),"method":RenderingServer.get_current_rendering_method(),
		"driver":RenderingServer.get_current_rendering_driver_name(),"renderer_device":RenderingServer.get_video_adapter_name(),
		"tests_run":checks,"failures":failures,"ticks":TICKS,"rows":rows,
		"scope":"exact glTF importer, scene/input, loaded shader resource, CPU reference; no rasterization"}))
	quit(0 if failures == 0 else 1)
