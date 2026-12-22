extends SceneTree
## Check that original baked paint is retained and only eligible dedicated
## plaster surfaces are enriched in the actual private district house catalog.
func _initialize()->void:
	run.call_deferred()
func run()->void:
	var world:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(world)
	await physics_frame
	if not world.build_ok:
		printerr("HOUSE_STUDIES_FAIL district build")
		quit(1);return
	var expected:=[124,128,133,134,139]
	var applied:={}
	var ok:=true
	for address:int in world.family_layer.houses:
		var h:Node3D=world.family_layer.houses[address]
		var observed:=0
		for candidate:Node in h.find_children("*","MeshInstance3D",true,false):
			var obj:=candidate as MeshInstance3D
			if obj.mesh==null:continue
			for i in obj.mesh.get_surface_count():
				var mat:=obj.get_surface_override_material(i) as ShaderMaterial
				if mat==null or not mat.resource_name.ends_with(" (metric relief)"):continue
				observed+=1
				var original:=obj.mesh.surface_get_material(i) as StandardMaterial3D
				ok=ok and original!=null and mat.get_shader_parameter("authored_paint")==original.albedo_texture
		var n:=int(h.get_meta("native_plaster_surfaces",-1))
		ok=ok and n==observed and (n>0)==(address in expected)
		if n>0:applied[address]=n
	ok=ok and applied.size()==5 and world.family_layer.houses.size()==20
	print("YOZGAND_NATIVE_HOUSE_ART ",JSON.stringify({"ok":ok,"houses":world.family_layer.houses.size(),"protected_studies":applied}))
	world.free()
	quit(0 if ok else 1)
