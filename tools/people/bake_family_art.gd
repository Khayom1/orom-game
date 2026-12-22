extends SceneTree
func _initialize()->void:
	for source:String in OS.get_cmdline_user_args():
		var doc:=GLTFDocument.new()
		var data:=GLTFState.new()
		data.handle_binary_image=GLTFState.HANDLE_BINARY_EMBED_AS_BASISU
		if doc.append_from_file(source,data)!=OK:quit(2);return
		var scene:=doc.generate_scene(data)
		var packed:=PackedScene.new()
		# ResourceSaver bundles dependencies and does not ship SDK or GLB parsing.
		var err:=packed.pack(scene)
		var out:="res://game/people/rigs/"+source.get_file().get_basename()+".scn"
		if err==OK: err=ResourceSaver.save(packed,out,ResourceSaver.FLAG_COMPRESS|ResourceSaver.FLAG_BUNDLE_RESOURCES)
		var anim:AnimationPlayer=scene.find_children("*","AnimationPlayer",true,false)[0]
		var mesh:MeshInstance3D=scene.find_children("*","MeshInstance3D",true,false)[0]
		print(source, " clips ",anim.get_animation_list()," rest AABB ",mesh.get_aabb()," xform ",mesh.transform," meshes ",mesh.mesh.get_surface_count()," status ",err)
		scene.free()
		if err!=OK:quit(3);return
	quit()
