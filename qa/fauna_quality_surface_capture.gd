extends SceneTree
## Separate FAUNA-03 posed art observer. Original main capture is untouched.
## Both assets: GLTFDocument.append_from_file -> generate_scene; no animations.
## https://docs.godotengine.org/en/4.6/classes/class_gltfdocument.html
## https://docs.godotengine.org/en/4.6/classes/class_meshinstance3d.html
const Writer = preload("res://qa/fauna_quality_json.gd")
const ENGINE_SHA256 := "f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
const REFERENCE_COMMIT := "9128dede07eb8beb06a2b84cb4275b5b8950de0b"
const ASSETS := ["assets/rural_fauna/goat.glb", "shaders/goat_coat.gdshader", "shaders/goat_details.gdshader"]
const PALETTES := [["cbbda1", "5a3e28"], ["d6c9b5", "39392f"], ["886044", "422e23"], ["e5d7bd", "a38159"]]
const VIEWS := [
	{"name":"front", "at":Vector3(.08,1.02,-3.05), "target":Vector3(0,.82,-.10), "fov":42.0},
	{"name":"side", "at":Vector3(3.10,1.0,-.06), "target":Vector3(0,.82,-.10), "fov":42.0},
	{"name":"rear", "at":Vector3(.08,1.02,3.0), "target":Vector3(0,.82,-.10), "fov":42.0},
	{"name":"face", "at":Vector3(.42,1.35,-2.05), "target":Vector3(0,1.24,-.86), "fov":38.0},
	{"name":"hoof", "at":Vector3(.53,.235,-.95), "target":Vector3(.185,.065,-.413), "fov":36.0},
]
const FEET := ["front_L_lower", "front_R_lower", "rear_L_lower", "rear_R_lower"]
var manifest:Dictionary = {}
var manifest_path := ""
var manifest_sha := ""
var output_dir := ""
var started_usec := 0
var world:Node3D
var camera:Camera3D
var title:Label
var models:Dictionary = {}
var checks:Array[Dictionary] = []
var pictures:Array[Dictionary] = []
var write_errors:Array[Dictionary] = []

func _initialize()->void:
	_run.call_deferred()

func check(name:String, passed:bool, detail:Variant=null)->bool:
	checks.append({"test":name, "passed":passed, "detail":detail})
	print("PASS " if passed else "FAIL ", name)
	return passed

func vector(value:Vector3)->Array:
	return [value.x,value.y,value.z]

func transform(value:Transform3D)->Array:
	return [vector(value.basis.x),vector(value.basis.y),vector(value.basis.z),vector(value.origin)]

func draw_frames(count:int)->void:
	for i in count:
		await process_frame
		await RenderingServer.frame_post_draw

func unchanged()->bool:
	for path:String in manifest.get("source_hashes", {}):
		if FileAccess.get_sha256(path)!=manifest.source_hashes[path]:return false
	for label:String in ["reference", "candidate"]:
		for item:Dictionary in manifest.inputs[label].values():
			if FileAccess.get_sha256(str(item.path))!=str(item.sha256):return false
	return FileAccess.get_sha256(manifest_path)==manifest_sha

func collect(node:Node, meshes:Array[MeshInstance3D], rigs:Array[Skeleton3D])->void:
	if node is MeshInstance3D:meshes.append(node)
	if node is Skeleton3D:rigs.append(node)
	if node is AnimationPlayer:
		(node as AnimationPlayer).stop()
		node.process_mode=Node.PROCESS_MODE_DISABLED
	for child:Node in node.get_children():collect(child,meshes,rigs)

func pose_signature(entry:Dictionary)->String:
	var rows:Array = []
	var rig:Skeleton3D = entry.rig
	rows.append(transform((entry.node as Node3D).global_transform))
	for bone in rig.get_bone_count():
		rows.append([rig.get_bone_name(bone),transform(rig.get_bone_pose(bone))])
	for mesh:MeshInstance3D in entry.meshes:rows.append(transform(mesh.global_transform))
	return JSON.stringify(rows).sha256_text()

func load_model(label:String)->Dictionary:
	var state := GLTFState.new()
	state.create_animations=false
	state.use_named_skin_binds=true
	state.handle_binary_image_mode=GLTFState.HANDLE_BINARY_IMAGE_MODE_EMBED_AS_UNCOMPRESSED
	var document := GLTFDocument.new()
	var source:Dictionary = manifest.inputs[label]
	var error:int = document.append_from_file(str(source[ASSETS[0]].path),state)
	if not check(label+" identical runtime GLTF import succeeds",error==OK,{"error":error}):return {}
	var generated:Node = document.generate_scene(state)
	if not check(label+" generated Node3D exists",generated is Node3D):
		if generated!=null:generated.free()
		return {}
	var model:Node3D = generated as Node3D
	model.name=label
	world.add_child(model)
	var meshes:Array[MeshInstance3D] = []
	var rigs:Array[Skeleton3D] = []
	collect(model,meshes,rigs)
	if not check(label+" retains one fifteen-bone skeleton",rigs.size()==1 and rigs[0].get_bone_count()==15):return {}
	var rig:Skeleton3D = rigs[0]
	rig.reset_bone_poses()
	var materials:Array[ShaderMaterial] = []
	for index in [1,2]:
		var shader := Shader.new()
		shader.code=FileAccess.get_file_as_string(str(source[ASSETS[index]].path))
		var material := ShaderMaterial.new()
		material.shader=shader
		materials.append(material)
	var surfaces := 0
	var triangles := 0
	var coat_surfaces := 0
	var opaque := true
	var skinned := true
	var surface_rows:Array[Dictionary] = []
	for mesh:MeshInstance3D in meshes:
		if mesh.mesh==null:skinned=false;continue
		for surface in mesh.mesh.get_surface_count():
			surfaces+=1
			var arrays:Array = mesh.mesh.surface_get_arrays(surface)
			var vertices:PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices:PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var source_material:Material = mesh.mesh.surface_get_material(surface)
			var coat:bool = source_material!=null and source_material.resource_name.to_lower().contains("coat")
			coat_surfaces+=int(coat)
			opaque=opaque and source_material is BaseMaterial3D and (source_material as BaseMaterial3D).transparency==BaseMaterial3D.TRANSPARENCY_DISABLED
			skinned=skinned and mesh.mesh is ArrayMesh and mesh.mesh.surface_get_primitive_type(surface)==Mesh.PRIMITIVE_TRIANGLES and mesh.get_blend_shape_count()==0
			var count:int = indices.size() if not indices.is_empty() else vertices.size()
			triangles+=int(float(count)/3.0)
			mesh.set_surface_override_material(surface,materials[0 if coat else 1])
			surface_rows.append({"mesh":str(mesh.get_path()),"surface":surface,"vertices":vertices.size(),"indices":indices.size(),"coat":coat,"source_material":source_material.resource_name if source_material!=null else ""})
	check(label+" has two opaque surfaces and no blend shapes",surfaces==2 and coat_surfaces==1 and opaque and skinned,surface_rows)
	check(label+" respects twelve-thousand triangle cap",triangles>0 and triangles<=12000,{"triangles":triangles})
	var entry:Dictionary = {"node":model,"rig":rig,"meshes":meshes,"materials":materials,
		"info":{"runtime_import":"GLTFDocument.append_from_file / generate_scene","create_animations":false,"use_named_skin_binds":true,"bones":rig.get_bone_count(),"triangles":triangles,"surface_rows":surface_rows},"bake":{}}
	entry.pose_signature=pose_signature(entry)
	model.visible=false
	return entry

func bind_name(skin:Skin, rig:Skeleton3D, index:int)->String:
	if index<0 or index>=skin.get_bind_count():return ""
	var named:String = str(skin.get_bind_name(index))
	if not named.is_empty():return named if rig.find_bone(named)>=0 else ""
	var bone:int = skin.get_bind_bone(index)
	return rig.get_bone_name(bone) if bone>=0 and bone<rig.get_bone_count() else ""

func bake_bearing(entry:Dictionary, picture_name:String)->Dictionary:
	# Pinned implementation preserves source vertex/index order for valid
	# triangle surfaces. JOINT values index Skin binds, not Skeleton3D bones.
	# https://github.com/godotengine/godot/blob/7d41c59c4/scene/3d/mesh_instance_3d.cpp
	var began:int = Time.get_ticks_usec()
	var result:Dictionary = {"available":false,"picture":picture_name,"api":"MeshInstance3D.bake_mesh_from_current_skeleton_pose","engine_render_frame":Engine.get_frames_drawn(),"physics_frame":Engine.get_physics_frames(),"meshes":[],"feet":[],"errors":[],"scope":"Optional QA-only GPU-stalling skin snapshot at static rest. Exported vertices are selected by actual registered Skin binds and lowest rigid lower-limb vertices. Horizontal y=0 is a display plane, not a physical collision/contact test. Blend shapes and vertex-shader displacement are not baked."}
	var groups:Dictionary = {}
	for foot:String in FEET:groups[foot]=[]
	var maximum_rest_delta := 0.0
	for mesh:MeshInstance3D in entry.meshes:
		var reference:SkinReference = mesh.get_skin_reference()
		var rig:Skeleton3D = mesh.get_node_or_null(mesh.skeleton) as Skeleton3D
		if reference==null or rig==null or not reference.get_skeleton().is_valid():
			result.errors.append("Unregistered skin or unresolved skeleton: "+str(mesh.get_path()));continue
		var skin:Skin = reference.get_skin()
		if skin==null:
			result.errors.append("Registered skin is null");continue
		var baked:ArrayMesh = mesh.bake_mesh_from_current_skeleton_pose()
		if baked==null or baked.get_surface_count()!=mesh.mesh.get_surface_count():
			result.errors.append("Baked/source surface correspondence unavailable");continue
		var binds:Array = []
		for bind in skin.get_bind_count():binds.append({"bind":bind,"bone":bind_name(skin,rig,bind)})
		result.meshes.append({"path":str(mesh.get_path()),"global_transform":transform(mesh.global_transform),"skeleton_transform":transform(rig.global_transform),"binds":binds,"surfaces":baked.get_surface_count()})
		for surface in mesh.mesh.get_surface_count():
			var original:Array = mesh.mesh.surface_get_arrays(surface)
			var actual:Array = baked.surface_get_arrays(surface)
			var source_vertices:PackedVector3Array = original[Mesh.ARRAY_VERTEX]
			var vertices:PackedVector3Array = actual[Mesh.ARRAY_VERTEX]
			var joints:PackedInt32Array = original[Mesh.ARRAY_BONES]
			var weights:PackedFloat32Array = original[Mesh.ARRAY_WEIGHTS]
			var stride:int = 8 if weights.size()==vertices.size()*8 else 4
			if vertices.size()!=source_vertices.size() or weights.size()!=vertices.size()*stride or joints.size()!=weights.size():
				result.errors.append("Vertex/weight correspondence mismatch");continue
			for index in vertices.size():
				maximum_rest_delta=maxf(maximum_rest_delta,vertices[index].distance_to(source_vertices[index]))
				var named := ""
				for slot in stride:
					if weights[index*stride+slot]>.999:named=bind_name(skin,rig,joints[index*stride+slot])
				if not groups.has(named):continue
				var point:Vector3 = mesh.global_transform*vertices[index]
				if not point.is_finite():result.errors.append("Nonfinite baked vertex");continue
				groups[named].append({"surface":surface,"vertex":index,"mesh":str(mesh.get_path()),"world":vector(point),"local":vector(vertices[index])})
	for foot:String in FEET:
		var candidates:Array = groups[foot]
		if candidates.is_empty():result.errors.append("No rigid lower-limb vertices: "+foot);continue
		var lowest := INF
		for row:Dictionary in candidates:lowest=minf(lowest,float(row.world[1]))
		var bearing:Array[Dictionary] = []
		for row:Dictionary in candidates:
			if float(row.world[1])<=lowest+.00015:bearing.append(row)
		if bearing.is_empty() or bearing.size()>256:
			result.errors.append("Bearing selection unavailable or over fixed bound: "+foot);continue
		result.feet.append({"bone":foot,"minimum_world_y_m":lowest,"display_plane_y_m":0.0,"vertices":bearing})
	result.maximum_rest_vertex_delta_m=maximum_rest_delta
	if maximum_rest_delta>.0005:result.errors.append("Rest bake differs from source vertices; coordinate/pose assumption is not accepted")
	result.same_frame=Engine.get_frames_drawn()==int(result.engine_render_frame) and Engine.get_physics_frames()==int(result.physics_frame)
	result.available=result.errors.is_empty() and result.feet.size()==4 and result.same_frame
	result.wall_usec=Time.get_ticks_usec()-began
	return result

func setup_scene()->void:
	world=Node3D.new();world.name="PosedArtPairs";root.add_child(world)
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("747d7c")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color.WHITE
	environment.ambient_light_energy=.55
	var holder := WorldEnvironment.new();holder.environment=environment;world.add_child(holder)
	var light := DirectionalLight3D.new();light.rotation_degrees=Vector3(-48,-32,0)
	light.light_energy=1.15;light.shadow_enabled=true;light.directional_shadow_max_distance=12.0
	light.shadow_bias=.02;light.shadow_normal_bias=.10;world.add_child(light)
	var plane := MeshInstance3D.new();var shape := PlaneMesh.new();shape.size=Vector2(9,9)
	plane.mesh=shape;var floor_material := StandardMaterial3D.new()
	floor_material.albedo_color=Color("5e6658");floor_material.roughness=.94
	plane.material_override=floor_material;world.add_child(plane)
	camera=Camera3D.new();camera.near=.025;camera.far=20.0;world.add_child(camera);camera.make_current()
	var ui := CanvasLayer.new();world.add_child(ui)
	title=Label.new();title.position=Vector2(24,16);title.add_theme_font_size_override("font_size",18);ui.add_child(title)
	root.size=Vector2i(1280,720);root.scaling_3d_scale=1.0;root.msaa_3d=Viewport.MSAA_2X
	root.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED;root.use_taa=false

func save_picture(label:String, palette:int, view:Dictionary)->void:
	var entry:Dictionary = models[label]
	for key:String in models:(models[key].node as Node3D).visible=key==label
	var material:ShaderMaterial = entry.materials[0]
	material.set_shader_parameter("coat_color",Color(PALETTES[palette][0]))
	material.set_shader_parameter("marking_color",Color(PALETTES[palette][1]))
	camera.global_position=view.at;camera.fov=float(view.fov);camera.look_at(view.target)
	var name:String = "palette%02d-%s-%s"%[palette+1,str(view.name),label]
	title.text="OROM FAUNA-03 | palette %d | %s | %s | static posed art"%[palette+1,label,str(view.name)]
	await draw_frames(3)
	var render_frame:int = Engine.get_frames_drawn();var physics_frame:int = Engine.get_physics_frames()
	var pose_now:String = pose_signature(entry)
	var image:Image = root.get_texture().get_image()
	var path:String = output_dir.path_join(name+".png")
	var saved:bool = image!=null and not image.is_empty() and image.get_size()==Vector2i(1280,720) and image.save_png(path)==OK
	image=null
	check(name+" original PNG saved",saved)
	var fresh_bake := false
	if str(view.name)=="hoof" and entry.bake.is_empty():
		entry.bake=bake_bearing(entry,name);fresh_bake=true
	var same_frame:bool = render_frame==Engine.get_frames_drawn() and physics_frame==Engine.get_physics_frames()
	check(name+" keeps static pose and observed frame",pose_now==str(entry.pose_signature) and same_frame)
	pictures.append({"name":name,"pair":"palette%02d-%s"%[palette+1,str(view.name)],"variant":label,"palette":palette+1,"view":str(view.name),"path":path,"sha256":FileAccess.get_sha256(path) if saved else "","engine_render_frame":render_frame,"physics_frame":physics_frame,"same_frame":same_frame,"pose_signature":pose_now,"camera_transform":transform(camera.global_transform),"camera_fov_degrees":camera.fov,"camera_near":camera.near,"fresh_bake":fresh_bake,"bake_picture":entry.bake.get("picture",null),"bake_available":entry.bake.get("available",null),"coat_color":PALETTES[palette][0],"marking_color":PALETTES[palette][1]})
	var checkpoint:Dictionary = Writer.write_atomic(output_dir.path_join("progress.json"),{"complete":false,"pictures":pictures,"checks":checks,"launch_sha256":manifest_sha})
	if not bool(checkpoint.get("ok",false)):write_errors.append(checkpoint)

func finish()->void:
	check("twenty original view pairs and forty PNGs completed",pictures.size()==40)
	var pairs:Dictionary = {}
	for picture:Dictionary in pictures:
		if not pairs.has(picture.pair):pairs[picture.pair]=[]
		pairs[picture.pair].append(picture)
	var matched:bool = pairs.size()==20
	for entries:Array in pairs.values():
		if entries.size()!=2:matched=false;continue
		var first:Dictionary = entries[0];var second:Dictionary = entries[1]
		matched=matched and first.variant=="reference" and second.variant=="candidate" and first.camera_transform==second.camera_transform and first.camera_fov_degrees==second.camera_fov_degrees and first.coat_color==second.coat_color and first.marking_color==second.marking_color
	check("every pair uses the identical camera and original palette",matched)
	check("source, exact input snapshots and launch stayed unchanged",unchanged())
	check("official engine stayed unchanged",FileAccess.get_sha256(OS.get_executable_path())==ENGINE_SHA256)
	check("incremental evidence writes succeeded",write_errors.is_empty(),write_errors)
	var model_report:Dictionary = {}
	var baked_complete:bool = models.size()==2
	for label:String in models:
		model_report[label]={"import":models[label].info,"pose_signature":models[label].pose_signature,"bake":models[label].bake}
		baked_complete=baked_complete and bool(models[label].bake.get("available",false))
	var reference:WeakRef = weakref(world) if is_instance_valid(world) else null
	if is_instance_valid(world):world.queue_free()
	models.clear()
	await draw_frames(6)
	check("posed observer world was freed",reference==null or reference.get_ref()==null)
	var report:Dictionary = {"complete":true,"passed":checks.all(func(row):return row.passed),"launch_sha256":manifest_sha,"launch":manifest,"engine":Engine.get_version_info(),"engine_sha256":ENGINE_SHA256,"renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"adapter":RenderingServer.get_video_adapter_name(),"adapter_api":RenderingServer.get_video_adapter_api_version(),"display":DisplayServer.get_name(),"display_environment":OS.get_environment("DISPLAY"),"platform":OS.get_name(),"checks":checks,"pictures":pictures,"models":model_report,"baked_bearing_optional":true,"baked_bearing_complete":baked_complete,"wall_seconds":float(Time.get_ticks_usec()-started_usec)/1000000.0,"scope":"Static posed art comparison only. Both exact asset/shader triples pass through the same runtime GLTFDocument settings, four unchanged palettes and identical pair cameras/light. No gameplay, gait/collision grounding, dynamic anatomy, subjective quality or performance acceptance. Skin baking is optional QA-only GPU-stalling geometry evidence, never a substitute for the separate full-main gate.","scene":{"background":"747d7c","ambient_energy":.55,"directional_rotation_degrees":[-48,-32,0],"directional_energy":1.15,"shadow_bias":.02,"shadow_normal_bias":.10,"shadow_max_distance":12.0,"display_plane_y":0.0,"msaa":"2x","taa":false,"resolution":[1280,720]},"api_sources":["https://docs.godotengine.org/en/4.6/classes/class_gltfdocument.html","https://docs.godotengine.org/en/4.6/classes/class_meshinstance3d.html","https://github.com/godotengine/godot/blob/7d41c59c4/scene/3d/mesh_instance_3d.cpp"]}
	var path:String = output_dir.path_join("report.json")
	var receipt:Dictionary = Writer.write_atomic(path,report)
	var written:bool = bool(receipt.get("ok",false))
	if written:
		var completed:Dictionary = Writer.write_atomic(output_dir.path_join("complete.json"),{"complete":true,"passed":report.passed,"report_sha256":FileAccess.get_sha256(path),"writer":receipt})
		written=bool(completed.get("ok",false))
	var passed:bool = report.passed and written
	print("OROM_FAUNA_SURFACE_CAPTURE_OK" if passed else "OROM_FAUNA_SURFACE_CAPTURE_FAILED")
	quit(0 if passed else 1)

func _run()->void:
	started_usec=Time.get_ticks_usec()
	for argument:String in OS.get_cmdline_user_args():
		if argument.begins_with("--fauna-surface-launch="):manifest_path=argument.trim_prefix("--fauna-surface-launch=")
	manifest_sha=OS.get_environment("OROM_FAUNA_SURFACE_LAUNCH_SHA256")
	if manifest_path.is_empty() or manifest_sha.is_empty() or FileAccess.get_sha256(manifest_path)!=manifest_sha:
		push_error("Use the coordinated surface launcher with a fresh manifest");quit(2);return
	var parsed:Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if not parsed is Dictionary:
		push_error("Surface launch manifest is not an object");quit(2);return
	manifest=parsed;output_dir=str(manifest.get("output_dir",""))
	if output_dir.is_empty() or manifest.get("kind")!="fauna03_posed_surface_pairs" or manifest.get("reference_commit")!=REFERENCE_COMMIT or manifest.get("prepare_only")!=false:
		push_error("Surface launch contract mismatch");quit(2);return
	check("official engine and Mobile Vulkan are active",FileAccess.get_sha256(OS.get_executable_path())==ENGINE_SHA256 and RenderingServer.get_current_rendering_method()=="mobile" and RenderingServer.get_current_rendering_driver_name()=="vulkan")
	if not check("all declared source/input bytes match before loading",unchanged()):await finish();return
	setup_scene()
	for label:String in ["reference","candidate"]:
		var entry:Dictionary = load_model(label)
		if entry.is_empty():await finish();return
		models[label]=entry
	for palette in PALETTES.size():
		for view:Dictionary in VIEWS:
			for label:String in ["reference","candidate"]:
				if float(Time.get_ticks_usec()-started_usec)/1000000.0>float(manifest.native_timeout_seconds)-15.0:
					check("posed capture remains within its original native budget",false)
					await finish();return
				await save_picture(label,palette,view)
	await finish()
