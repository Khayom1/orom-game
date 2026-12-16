extends SceneTree

var failures := 0
func _initialize() -> void:
 call_deferred("run")
func require(ok: bool, description: String) -> void:
 if not ok:
  failures += 1
  push_error(description)

func run() -> void:
 var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://manifest.json"))
 for path in index.files:
  var digest := FileAccess.get_sha256("res://" + str(path))
  print("SHA256 ", path, " ", digest)
  require(digest == index.files[path].sha256, "hash " + path)
 var energies := {"day":1., "night":0.26, "fog":0.5, "ambient_fallback":0.}
 var tint: Dictionary = {}
 var stage_meshes := 0
 for label in energies:
  var scene: Node3D = (load("res://%s.tscn"%label) as PackedScene).instantiate()
  root.add_child(scene)
  await process_frame
  var env: Environment = scene.get_node("Environment").environment
  var key: DirectionalLight3D = scene.get_node("Key")
  var camera: Camera3D = scene.get_node("Camera")
  require(root.get_camera_3d() == camera and camera.current, "inactive camera")
  require(camera.is_position_in_frustum(Vector3(0, 1, 0)), "center outside view")
  require(camera.is_position_in_frustum(Vector3(-1,1.5,0)), "house outside view")
  require(camera.is_position_in_frustum(Vector3(2,0.5,-1)), "stone outside view")
  require(env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR, "ambient source must be Color, not Sky")
  require(env.background_mode == Environment.BG_COLOR, "wrong background")
  require(env.ambient_light_energy > 0. and env.ambient_light_color.get_luminance() > 0., "no ambient")
  require(env.fog_enabled == (label == "fog"), "fog selection")
  require(not env.volumetric_fog_enabled and not env.ssr_enabled, "nonmobile effects")
  require(is_equal_approx(env.fog_density, .075), "fog density")
  require(not key.shadow_enabled and is_equal_approx(key.light_energy, energies[label]), "directional light")
  var names: Array = scene.get_node("Stage").find_children("*","MeshInstance3D",true,false)
  require(names.size() == 1, "unexpected stage mesh count")
  for instance in names:
   var mesh: Mesh = instance.mesh
   require(mesh.get_surface_count()==1, "draw surface count")
   var a := mesh.surface_get_arrays(0)
   var idx = a[Mesh.ARRAY_INDEX]
   var tris: int = (idx.size() if idx != null else a[Mesh.ARRAY_VERTEX].size())/3
   require(tris==104, "mesh triangle count")
   stage_meshes += 1
  tint[label] = env.ambient_light_color.get_luminance()
  print(label," camera_center=true house=true rock=true stage_meshes=", names.size()," ambient_source=",env.ambient_light_source," ambient_luma=",tint[label], " light_energy=",key.light_energy, " fog=", env.fog_enabled, " density=",env.fog_density, " shadows=",key.shadow_enabled)
  root.remove_child(scene)
  scene.free()
  await process_frame
 require(tint.day > tint.fog and tint.fog > tint.night, "ambient luminance order")
 require(stage_meshes == 4, "stage count")
 print("J3_013_SCENE_AUDIT failures=",failures, " scope=standalone scene semantics only; no rendered pixels, FPS, device, or world")
 quit(0 if failures == 0 else 1)
