extends Node3D

const Rig = preload("res://rig.gd")
const CENTER := Vector3(0,.72,0)
const VIEWS := {
	"angle":[Vector3(-5.5,2.5,-5.5), CENTER, 21.0],
	"front":[Vector3(0,1.17,-7.4), CENTER, 20.0],
	"rear":[Vector3(0,1.17,7.4), CENTER, 20.0],
	"side":[Vector3(-8.8,1.18,0), CENTER, 18.0],
	"top":[Vector3(0,9.2,.001), CENTER, 31.0],
	"rear_angle":[Vector3(-5.5,2.5,5.5), CENTER, 21.0],
	"cabin":[Vector3(.0,1.21,.55), Vector3(0,.78,-.55), 54.0],
	"driver":[Vector3(-.36,1.155,.05), Vector3(-.36,.95,-.6), 66.0],
	"doors":[Vector3(-7,2.85,5.2), Vector3(0,.76,0), 22.0],
	"open":[Vector3(-7,3.4,-5.7), Vector3(0,1,0), 25.0],
	"dark_blue":[Vector3(5.5,2,-6.2), CENTER, 20.0],
	"muted_green":[Vector3(6.2,2,5.5), CENTER, 20.0],
	"night":[Vector3(-5.5,1.65,-6.8), Vector3(0,.63,-.42), 23.0],
	"rain":[Vector3(-6.2,2.1,-5.5), CENTER, 20.0]
}
var rig: Rig
var fleet := preload("res://fleet.gd").new()
var cam: Camera3D
var env := Environment.new()
var key: DirectionalLight3D
var rim: DirectionalLight3D
var ground := ShaderMaterial.new()
var rain: MultiMeshInstance3D
var beams: Node3D
var output := ProjectSettings.globalize_path("res://").path_join("../out/godot").simplify_path()
var options := OS.get_cmdline_user_args()

func _ready() -> void:
	var mounts := [Node3D.new()]
	add_child(mounts[0])
	if "--validate-lod" in options:
		get_tree().quit(0 if validate_lod(mounts) else 1)
		return
	if not fleet.refresh(mounts, CENTER):
		get_tree().quit(1)
		return
	rig = fleet.bindings[mounts[0]]
	print("Bound ",rig.parts.size()," pivots, ",rig.finishes.keys()," finishes")
	if "--validate" in options:
		get_tree().quit(0 if validate_rig() else 1)
		return
	setup_studio()
	if options.is_empty() or "--inspect" in options:
		var controls := preload("res://inspect.gd").new()
		add_child(controls)
		controls.start(self)
		return
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		get_tree().quit(1)
		return
	view("angle")
	for i in 4:
		await RenderingServer.frame_post_draw
	if "--entry" in options:
		var ok := await preload("res://entry.gd").new().record(self, "--sample" in options)
		get_tree().quit(0 if ok else 1)
		return
	if "--lod" in options:
		# Move the camera for actual distance selection. Zoom for a comparable crop.
		env.fog_enabled = false
		key.directional_shadow_max_distance = 65
		for distance in [8., 24., 48.]:
			var ray := (VIEWS.angle[0] - CENTER) as Vector3
			cam.look_at_from_position(CENTER + ray.normalized()*distance, CENTER)
			cam.fov = rad_to_deg(2 * atan(1.45 / distance))
			if not fleet.refresh(mounts, cam.global_position):
				get_tree().quit(1)
				return
			rig = fleet.bindings[mounts[0]]
			rig.paint("gray")
			await save_frame("lod%d" % fleet.levels[mounts[0]])
	elif "--movie" in options:
		await motion()
	elif "--stills" in options:
		for id in ["angle","rear_angle","front","side","cabin","driver","doors","open","dark_blue","muted_green","night","rain","top","rear"]:
			view(id)
			await save_frame(id)
	else:
		await save_frame("angle")
	get_tree().quit()

func setup_studio() -> void:
	cam = Camera3D.new()
	key = DirectionalLight3D.new()
	rim = DirectionalLight3D.new()
	rain = MultiMeshInstance3D.new()
	beams = Node3D.new()
	add_child(cam)
	cam.near = .018
	cam.far = 80
	cam.make_current()
	var world := WorldEnvironment.new()
	add_child(world)
	world.environment = env
	var boxes := ShaderMaterial.new()
	boxes.shader = preload("res://softbox.gdshader")
	env.sky = Sky.new()
	env.sky.sky_material = boxes
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 3
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 11
	env.fog_depth_end = 28
	env.fog_density = 1.
	env.fog_sky_affect = 1.
	env.fog_light_color = Color(.28,.33,.41)
	add_child(key)
	key.light_color = Color("fff2df")
	key.look_at_from_position(Vector3(-4,7,-4), Vector3.ZERO)
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key.directional_shadow_max_distance = 14
	key.shadow_enabled = true
	key.shadow_normal_bias = 1.35
	key.shadow_bias = .17
	key.shadow_blur = 1.6
	add_child(rim)
	rim.look_at_from_position(Vector3(2,2.2,4.5), Vector3.ZERO)
	rim.light_color = Color("d0e3ff")
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(110,110)
	floor_mesh.mesh = plane
	floor_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ground.shader = preload("res://floor.gdshader")
	floor_mesh.material_override = ground
	add_child(floor_mesh)
	add_child(beams)
	for x in [-.56,.56]:
		var light := SpotLight3D.new()
		beams.add_child(light)
		light.position = Vector3(x,.65,-2.03)
		light.rotation_degrees.x = -17
		light.light_color = Color("ffead0")
		light.light_energy = 9
		light.spot_angle = 40
		light.spot_range = 7.5
	setup_rain()

func setup_rain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2007
	var drop := BoxMesh.new()
	drop.size = Vector3(.002,.082,.002)
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(.8,.9,1.,.33)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = water
	var drops := MultiMesh.new()
	drops.transform_format = MultiMesh.TRANSFORM_3D
	drops.mesh = drop
	drops.instance_count = 2800
	for i in drops.instance_count:
		var p := Vector3(rng.randf_range(-5,5),rng.randf_range(.04,5),rng.randf_range(-6,4))
		if abs(p.x)<.9 and abs(p.z)<2.1 and p.y<1.47:
			p.y += 1.5
		drops.set_instance_transform(i, Transform3D(Basis(Vector3.BACK,.18),p))
	rain.multimesh = drops
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(rain)

func view(id: String) -> void:
	var preset: Array = VIEWS[id]
	cam.look_at_from_position(preset[0],preset[1])
	cam.fov = preset[2]
	var night := id == "night"
	var wet := id == "rain"
	var cabin := id in ["driver","cabin"]
	rain.visible = wet
	beams.visible = wet or night
	env.fog_light_energy = .16 if night else (.69 if wet else 1.0)
	ground.set_shader_parameter("wet",1. if wet else 0.)
	env.background_energy_multiplier = .19 if night else (.75 if wet else 1.)
	env.ambient_light_energy = 1.6 if cabin else .88
	key.light_energy = .12 if night else (.36 if wet else .78)
	rim.light_energy = .17 if night else .32
	rig.paint(id if id in Rig.PAINT else "gray")
	rig.lamps(beams.visible, night)
	rig.wipers(wet,.42)
	rig.cockpit(0,0,850,.63,.42,Vector2.ZERO)
	for part in Rig.PARTS.slice(0,6):
		var ajar: bool = id == "open" or (id == "doors" and part.begins_with("Door"))
		rig.panel(part, 1 if ajar else 0)

func save_frame(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if img == null or img.save_png(output.path_join(label+".png")) != OK:
		push_error("Frame capture failed")
		get_tree().quit(1)
		await get_tree().process_frame
	print("Saved ", label)

func motion() -> void:
	output = output.path_join("frames")
	if DirAccess.make_dir_recursive_absolute(output) != OK:
		get_tree().quit(1)
		return
	view("open")
	for i in 96:
		var t := i / 24.0
		var doors := smoothstep(.2,1.6,t) - smoothstep(2.45,3.89,t)
		var lids := smoothstep(.6,1.98,t) - smoothstep(2.21,3.57,t)
		for id in Rig.PARTS.slice(0,6):
			rig.panel(id, doors if id.begins_with("Door") else lids)
		var turn := .72 + .44 * t
		cam.look_at_from_position(Vector3(-9*sin(turn),3.1,-9*cos(turn)),Vector3(0,.95,0))
		await save_frame("%04d" % i)

# Exercise the exported hierarchy. This checks linkage, not panel clearance.
func validate_rig() -> bool:
	for id in Rig.PARTS.slice(0,6):
		var pivot: Node3D = rig.parts[id]
		var hinge := pivot.global_transform
		var sample := hinge.origin
		var direction := Vector3.UP
		if id.begins_with("Door"):
			direction = Vector3.LEFT if id.ends_with("L") else Vector3.RIGHT
			if direction.dot(sample) < .6:
				push_error("Door on wrong side: " + id)
				return false
		sample.z += -.8 if id=="Bonnet" else .8
		rig.panel(id, 1)
		var motion := pivot.global_transform * hinge.affine_inverse() * sample - sample
		if motion.dot(direction) < .5 or not hinge.origin.is_equal_approx(pivot.global_position):
			push_error("Invalid panel direction or pivot: " + id)
			return false
		rig.panel(id,0)
	for id in Rig.PARTS.slice(6,10):
		var hub: Node3D = rig.parts[id]
		var front := str(id).begins_with("WheelF")
		var x := (.742 if front else .73) * (-1 if str(id).ends_with("L") else 1)
		var expected := Vector3(x,.3,-1.266 if front else 1.340)
		rig.wheel(id,.025,.31,0.)
		if hub.global_position.distance_to(expected + Vector3.UP*.025) > .0005:
			push_error("Wheel offset outside tolerance: " + id)
			return false
		if front:
			var brake: Node3D = rig.parts[str(id).replace("Wheel","Brake")]
			var before := brake.global_transform
			rig.wheel(id,.025,.31,1.2)
			if not brake.global_transform.is_equal_approx(before) or not brake.global_position.is_equal_approx(hub.global_position):
				push_error("Brake carrier detached or spinning: " + id)
				return false
		rig.wheel(id,0,0,0)
	rig.wipers(true,.6)
	rig.cockpit(45,82,3050,.9,.5,Vector2(-1,1))
	for id in Rig.PARTS.slice(10,18):
		if rig.parts[id].transform.is_equal_approx(rig.rest[id]):
			push_error("Inactive swivel: " + id)
			return false
	rig.cockpit(0,0,0,0,0,Vector2.ZERO)
	rig.wipers(false,.6)
	for id in Rig.PARTS:
		if not rig.parts[id].transform.is_equal_approx(rig.rest[id]):
			push_error("Failed to return to rest: " + id)
			return false
	return rig.finishes.size()==4

func validate_lod(mounts: Array) -> bool:
	for i in range(1, 6):
		var mount := Node3D.new()
		add_child(mount)
		mount.position.z = [0., 4., 9., 18., 25., 50.][i]
		mounts.append(mount)
	for position in [0., 50., 0.]:
		if not fleet.refresh(mounts, Vector3(0,.7,position)):
			return false
		if fleet.levels.values().count(0) > fleet.NEAR_LIMIT:
			push_error("Exceeded near detail budget")
			return false
		for mount in mounts:
			if mount.get_child_count() != 1 or fleet.bindings[mount].finishes.size() != 4:
				return false
		print("Camera Z ",position," detail by mount ",fleet.levels.values())
		if position == 0 and fleet.levels.values() != [0,0,1,1,1,2]:
			return false
		if position == 50 and fleet.levels.values() != [2,2,2,1,1,0]:
			return false
	return true
