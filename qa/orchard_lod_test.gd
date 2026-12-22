extends SceneTree
## Actual Mobile mesh/buffer/camera/collider regression against source15.
## Headless DummyRenderingServer returns identity for instance readback.
const World=preload("res://game/rural_world.gd")
const Previous=preload("res://qa/fixtures/rural_world_5ca9795.gd")
const Rural=preload("res://game/rural_layout.gd")
const Climate=preload("res://game/climate.gd")
const LOD=preload("res://game/orchard_lod.gd")
const SOURCES:=["game/orchard_lod.gd","game/rural_world.gd","game/main.gd","game/nature.gd","game/rural_layout.gd","shaders/foliage.gdshader","qa/fixtures/rural_world_5ca9795.gd","qa/fixtures/render_work_5ca9795.json","qa/orchard_lod_test.gd"]
var checks:Array[Dictionary]=[]
var world:Node3D
var group:Node3D
var eye:Camera3D
var scene:Node3D

func _initialize()->void:run.call_deferred()
func check(label:String,ok:bool,detail:Variant="")->void:
	checks.append({"test":label,"passed":ok,"detail":detail})
	print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func hashes()->Dictionary:
	var result:Dictionary={}
	for path in SOURCES:result[path]=FileAccess.get_sha256("res://"+path)
	return result
func buffers_are_exact()->bool:
	var seen:Dictionary={}
	for lod in 3:
		var ids:PackedInt32Array=group.diagnostics().ids_by_lod[lod]
		for layer in 2:
			var visual:MultiMeshInstance3D=group.buckets[lod*2+layer]
			var mm:MultiMesh=visual.multimesh
			if mm.instance_count!=30 or mm.visible_instance_count!=ids.size():return false
			if visual.visible!=(not ids.is_empty()):return false
			for slot in ids.size():
				if mm.get_instance_transform(slot)!=group.transforms[ids[slot]]:return false
		for id in ids:
			if seen.has(id) or group.membership[id]!=lod:return false
			seen[id]=true
	for id in 30:
		if (group.membership[id]<3)!=seen.has(id):return false
	return true
func close_detail_is_preserved(cameras:Array[Camera3D])->bool:
	for id in 30:
		var bound:AABB=group._world_bounds[id]
		for camera in cameras:
			var closest:=camera.global_position.clamp(bound.position,bound.end)
			if camera.global_position.distance_to(closest)<=25.0 and group.membership[id]!=0:return false
	return true

func run()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="mobile":
		push_error("Orchard buffer proof requires actual Mobile/Vulkan; headless dummy returns identity transforms and an empty buffer.")
		quit(1);return
	var before:=hashes()
	Engine.max_fps=60
	scene=Node3D.new();root.add_child(scene)
	var player:=CharacterBody3D.new();scene.add_child(player)
	player.position=Vector3(-390,Rural.height(-390,705),705)
	eye=Camera3D.new();scene.add_child(eye);eye.position=player.position+Vector3.UP*1.7;eye.make_current()
	world=World.new();scene.add_child(world);world.setup(player,Climate.new(),null);world.set_process(false)
	var phone_view:=SubViewport.new();scene.add_child(phone_view);phone_view.world_3d=scene.get_world_3d()
	phone_view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var phone_eye:=Camera3D.new();phone_view.add_child(phone_eye);phone_eye.make_current()
	world.set_render_camera_sources(root,phone_view)
	var definition:Dictionary={}
	for value in Rural.LANDMARKS:
		if value.id=="orchard":definition=value;break
	world._build_landmark(definition)
	var orchard:Node3D=world._landmark_nodes.orchard
	group=orchard.get_node("OrchardLOD");group.set_process(false)
	group.update_from_cameras(0,true)
	var measured:Dictionary=group.diagnostics()
	var reference:=Previous.new();scene.add_child(reference);reference.set_process(false)
	reference._tree_lods=world._tree_lods;reference._bark=world._bark;reference._leaf=world._leaf
	var old_node:=Node3D.new();scene.add_child(old_node);old_node.transform=orchard.global_transform
	var original:Array[Transform3D]=[]
	for row in 5:
		for column in 6:
			var x:float=orchard.position.x-20+column*8;var z:float=orchard.position.z-16+row*8
			original.append(Transform3D(Basis(Vector3.UP,(row+column)*.7).scaled(Vector3(.76,.78,.76)),Vector3(x,Rural.height(x,z),z)-orchard.position))
	reference._tree_instances(old_node,original);old_node.visible=false
	var old_mm:MultiMesh=old_node.get_node("TreeLOD0_0").multimesh
	var exact:bool=group.transforms.size()==30
	for i in 30:exact=exact and group.transforms[i]==old_mm.get_instance_transform(i)
	check("all30 transforms exactly preserve the published source15 assembly",exact)
	var meshes_equal:bool=group.buckets.size()==6
	var conservative_bounds:=true
	for lod in 3:
		for layer in 2:
			var visual:MultiMeshInstance3D=group.buckets[lod*2+layer]
			var previous:MultiMeshInstance3D=old_node.get_node("TreeLOD%d_%d"%[lod,layer])
			meshes_equal=meshes_equal and visual.multimesh.mesh==previous.multimesh.mesh and visual.material_override==previous.material_override
			meshes_equal=meshes_equal and visual.multimesh.instance_count==30 and visual.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for pose in original:conservative_bounds=conservative_bounds and visual.multimesh.custom_aabb.grow(.0001).encloses((pose*visual.multimesh.mesh.get_aabb()).grow(LOD.WIND_MARGIN))
	check("six fixed-capacity color buckets retain every mesh and material resource",meshes_equal)
	check("custom bounds contain every authored tree plus the wind excursion",conservative_bounds)
	var shadows_equal:=true
	for layer in 2:
		var current:MultiMeshInstance3D=orchard.get_node("TreeShadow%d"%layer)
		var previous:MultiMeshInstance3D=old_node.get_node("TreeShadow%d"%layer)
		shadows_equal=shadows_equal and current.multimesh.mesh==previous.multimesh.mesh and current.material_override==previous.material_override
		shadows_equal=shadows_equal and current.cast_shadow==previous.cast_shadow and current.visibility_range_end==previous.visibility_range_end and current.visibility_range_end_margin==previous.visibility_range_end_margin
		for id in 30:shadows_equal=shadows_equal and current.multimesh.get_instance_transform(id)==previous.multimesh.get_instance_transform(id)
	check("both original cheap shadow batches and ranges remain exact",shadows_equal)
	var trunks:StaticBody3D=orchard.get_child(0)
	var trunks_equal:=trunks.get_child_count()==30 and trunks.collision_layer==1
	for id in 30:
		var shape:CollisionShape3D=trunks.get_child(id)
		trunks_equal=trunks_equal and shape.position==original[id].origin+Vector3.UP and shape.shape.size==Vector3(.26,2,.26)
	check("all30 original physical trunk shapes and positions remain exact",trunks_equal)
	check("nominal orchard pose keeps30trees while actually reducing resource triangles",measured.lod_counts[0]>0 and measured.lod_counts[1]>0 and measured.lod_counts[0]+measured.lod_counts[1]+measured.lod_counts[2]==30 and measured.color_resource_triangles<30*measured.triangle_counts[0],measured)
	check("nominal orchard view uses at most six color batches",measured.color_batches<=6)
	check("both layers have exactly one buffer transform for every selected stableID",buffers_are_exact())
	check("every close canopy uses the original highest detail",close_detail_is_preserved([eye]))
	var uploads:int=group.diagnostics().bucket_uploads
	var writes:int=group.diagnostics().transform_writes
	for i in 20:group.update_from_cameras(.25)
	check("stationary periodic checks do not upload or rebuild transform buffers",group.diagnostics().bucket_uploads==uploads and group.diagnostics().transform_writes==writes)
	var near_everywhere:=true
	var exact_everywhere:=true
	for pose in original:
		eye.global_position=orchard.to_global(pose.origin)+Vector3(0,1.7,2)
		group.update_from_cameras(0)
		near_everywhere=near_everywhere and close_detail_is_preserved([eye])
		exact_everywhere=exact_everywhere and buffers_are_exact()
	check("camera movement updates near detail before waiting for periodic timer",near_everywhere)
	check("moving across every tree never duplicates or moves a stable transform",exact_everywhere)
	check("hysteresis holds higher detail but immediately admits a close tree",LOD._choose_lod(26.5,0)==0 and LOD._choose_lod(25.0,1)==0 and LOD._choose_lod(74.0,2)==1 and LOD._choose_lod(194.0,2)==3)
	eye.global_position=Vector3(600,150,1900);group.update_from_cameras(0)
	check("distant local camera culls color buckets even with a nearby remote observer",group.diagnostics().color_resource_triangles==0 and world.observers[0].distance_to(player.position)<.001)
	phone_eye.global_position=orchard.global_position+Vector3(0,1.7,-8)
	group.update_from_cameras(0,true)
	check("disabled pocketed phone viewport does not force orchard detail",group.diagnostics().color_resource_triangles==0 and group.diagnostics().camera_count==1)
	phone_view.render_target_update_mode=SubViewport.UPDATE_ALWAYS;group.update_from_cameras(0)
	check("actual enabled phone lens contributes its own close detail",group.diagnostics().color_resource_triangles>0 and group.diagnostics().camera_count==2 and close_detail_is_preserved([phone_eye]))
	phone_view.render_target_update_mode=SubViewport.UPDATE_DISABLED;group.update_from_cameras(.25)
	check("closing phone removes its detail demand without changing tree residency",group.diagnostics().color_resource_triangles==0 and group.transforms.size()==30)
	var alternative:=Camera3D.new();scene.add_child(alternative);alternative.global_position=orchard.global_position+Vector3(0,1.7,0);alternative.make_current()
	group.update_from_cameras(0)
	check("actual root viewport camera switch changes demand without tree traversal",group.diagnostics().color_resource_triangles>0 and close_detail_is_preserved([alternative]))
	check("every active buffer retains its fixed allocation after all transitions",group.buckets.all(func(value):return value.multimesh.instance_count==30) and buffers_are_exact())
	var owned:Array[WeakRef]=[]
	for visual in group.buckets:owned.append(weakref(visual.multimesh))
	var final_metrics:Dictionary=group.diagnostics()
	scene.queue_free()
	for i in 8:await process_frame
	check("orchard native buffers retire with their scene",owned.all(func(value):return value.get_ref()==null))
	var source_unchanged:=before==hashes()
	var passed:=source_unchanged and checks.all(func(value):return value.passed)
	DirAccess.make_dir_recursive_absolute("res://build")
	FileAccess.open("res://build/orchard-lod.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":passed,"checks":checks,"source_hashes":before,"source_unchanged":source_unchanged,"reference_commit":"5ca979591d8760753b10b6f8de190d0eee429306","nominal_pose":measured,"final_metrics":final_metrics,"engine":Engine.get_version_info().string,"renderer":RenderingServer.get_current_rendering_method(),"display_server":DisplayServer.get_name(),"adapter":RenderingServer.get_video_adapter_name(),"scope":"Actual Mobile/Vulkan instance-buffer readback, original geometry/collision and local viewport selection. Headless DummyRenderingServer cannot prove these buffers. Resource triangles are not a measured frame rate or whole-frame primitive total."},"\t"))
	print("OROM_ORCHARD_LOD_OK" if passed else "OROM_ORCHARD_LOD_FAILED");quit(0 if passed else 1)
